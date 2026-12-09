package wordpresshx.cli.project;

import reflaxe.php.ir.PhpDocShapeEntry;
import reflaxe.php.ir.PhpDocType;
import reflaxe.php.ir.PhpExpr;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpMethod;
import reflaxe.php.ir.PhpMethodDoc;
import reflaxe.php.ir.PhpParameter;
import reflaxe.php.ir.PhpQualifiedName;
import reflaxe.php.ir.PhpStmt;
import reflaxe.php.ir.PhpType;
import reflaxe.php.ir.PhpVisibility;
import wordpresshx.cli.project.PluginBlockRender.PluginBlockAttribute;
import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.PluginPlanRules.RestRules;

using wordpresshx.cli.project.PluginPlanTools;

/**
	The private adapter method that calls one loader, for a dynamic block's
	render adapter or a settings page's intro.

	A loader is stock Haxe in the private runtime, so its result is the
	runtime's values: an anonymous structure for a record, read through
	`(array)`, and the runtime's `Array_hx` for an Array, read through
	`haxe_items`. The method rebuilds it as plain PHP, field by field and
	item by item, as the REST adapter rebuilds a route's answer
	(`PluginRestAdapter.convert`): a record becomes the array keyed by field
	name that reflaxe.php reads as a record, an Array a PHP list. Only the
	declared fields are copied, and every value is checked against its
	declared type: a string, an int in Haxe's 32-bit range, a bool, or one
	of an enum abstract's constants. It returns the rebuilt value, or null
	when any value does not match (for example null from a loader that
	returns an Array without null safety), so the caller never passes a
	value of another type to the markup function.
**/
class PluginLoaderAdapter {
	/**
		The prefix of the parameters that take a block's checked attribute
		values. An attribute name has no underscore, so a prefixed name can
		be none of the variables that the rebuilding code uses (`record`,
		`result`, `items`, `list`, `item` and their numbered forms).
	**/
	static inline final ATTRIBUTE_PREFIX = "attribute_";

	/**
		The method `name`. When the loader takes the block's attributes
		record, `attributes` gives the private runtime's PHP class of the
		attributes class and the attributes in constructor order; the method
		takes their checked values, natively typed, and builds the object
		itself, so no private class appears in a public signature.
		`settingsObject` builds each settings object the loader takes.
	**/
	public static function method(loader:PluginLoader, name:String, attributes:Null<{className:String, fields:Array<PluginBlockAttribute>}>,
			privateClass:String->String, settingsObject:PluginSettingsParameter->PhpExpr):PhpMethod {
		final source = PluginPhpTarget.source(loader.location);
		final arguments:Array<PhpExpr> = attributes == null ? [] : [
			PhpNew("\\" + attributes.className, [for (field in attributes.fields) PhpVar(ATTRIBUTE_PREFIX + field.name)])
		];
		for (parameter in loader.settings) {
			arguments.push(settingsObject(parameter));
		}
		final call = PhpStaticCall("\\" + privateClass(loader.className), loader.methodName, arguments);
		final isRecord = switch loader.result {
			case ResponseRecord(_): true;
			case ResponseValue(_) | ResponseStringEnum(_) | ResponseIntEnum(_) | ResponseList(_): false;
		};
		final top = PhpVar(isRecord ? "record" : "result");
		final converted = PluginRestAdapter.convert(loader.result, top, true, 1, null, PhpNull);
		final body:Array<PhpStmt> = [PhpLocal(isRecord ? "record" : "result",
			isRecord ? PhpCastArray(call) : call)].concat(converted.prepare).concat(switch converted.check {
				case null: [PhpReturn(top)];
				case check: [PhpIf(check, [PhpReturn(top)]), PhpReturn(PhpNull)];
			});
		final parameters = attributes == null ? [] : [
			for (field in attributes.fields)
				PhpParameter.named(PhpIdentifier.named(ATTRIBUTE_PREFIX + field.name), switch field.value {
					case BlockString(_): PhpStringType;
					case BlockInt(_): PhpIntType;
					case BlockBool(_): PhpBoolType;
				})
		];
		final documentation = new PhpMethodDoc("Calls "
			+ loader.identity()
			+ " and rebuilds its result, "
			+ RestRules.responseSignature(loader.result, false)
			+ ", as plain PHP; null when a value does not match its declared type.",
			[], PhpDocType.union([docType(loader.result), PhpDocType.named(PhpQualifiedName.parse("null"))]), "The rebuilt result, or null.");
		return new PhpMethod(PhpPrivate, true, false, PhpIdentifier.named(name), parameters, source, PhpNullableType(PhpArrayType), body, null, documentation);
	}

	/** The PHPDoc type of a rebuilt value: the array shape reflaxe.php declares for a record, a list of them, or a scalar. */
	public static function docType(response:PluginResponse):PhpDocType {
		return switch response {
			case ResponseValue(HookInt) | ResponseIntEnum(_): PhpDocType.integer();
			case ResponseValue(HookBool): PhpDocType.boolean();
			case ResponseValue(_) | ResponseStringEnum(_): PhpDocType.string();
			case ResponseList(item): PhpDocType.array(PhpDocType.integer(), docType(item));
			case ResponseRecord(fields):
				PhpDocType.shape([
					for (field in fields)
						({
							key:PhpIdentifier.named(field.name), type:docType(field.type)
						} : PhpDocShapeEntry)
				]);
		};
	}

	/**
		The message that a markup adapter reports when the loader's result
		does not match: which plugin, which function, the declared type, and
		what it rendered instead. WordPress passes the message through
		`wp_kses`, which deletes `<{...}>` as a malformed tag, so the type is
		written without angle brackets (`plainType`).
	**/
	public static function mismatch(plan:PluginPlan, loader:PluginLoader, subject:String, outcome:String):String {
		return plan.name + " (" + plan.slug + "): " + subject + " received a value from its loader " + loader.identity() + " that does not match "
			+ plainType(loader.result) + "; " + outcome;
	}

	/**
		A result type as `responseSignature` writes it, with an Array written
		as "a list of" its item type instead of `Array<...>`. A loader's
		records are flat, so no angle bracket remains.
	**/
	static function plainType(response:PluginResponse):String {
		return switch response {
			case ResponseList(item): "a list of " + plainType(item);
			case ResponseValue(_) | ResponseStringEnum(_) | ResponseIntEnum(_) | ResponseRecord(_): RestRules.responseSignature(response, false);
		};
	}
}
