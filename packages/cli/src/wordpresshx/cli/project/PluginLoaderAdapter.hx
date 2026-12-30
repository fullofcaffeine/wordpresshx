package wordpresshx.cli.project;

import reflaxe.php.ir.PhpDocParameter;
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
import wordpress.hx.output._internal.UrlRule;
import wordpresshx.plan.PhpTargetRules;
import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.PluginPlanRules.RestRules;

using wordpresshx.cli.project.PluginPlanTools;

/** Checked scalar inputs in the private runtime constructor's field order. */
private typedef LoaderRecord = {
	var className:String;
	var fields:Array<{name:String, type:PhpType}>;
}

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
		The prefixes of the parameters that take checked attribute and context
		values. An attribute name has no underscore, so a prefixed name can
		be none of the variables that the rebuilding code uses (`record`,
		`result`, `items`, `list`, `item` and their numbered forms).
	**/
	static inline final ATTRIBUTE_PREFIX = "attribute_";

	static inline final CONTEXT_PREFIX = "context_";

	/**
		The method `name`. When the loader takes the block's attributes
		record, or an action its form object, `attributes` gives the private
		runtime's PHP class of that class and its fields in constructor
		order, each with its PHP type; the method takes their checked values,
		natively typed, and builds the object itself, so no private class appears in a public signature.
		A block context uses its own prefix so fields can share names with attributes.
		`settingsObject` builds each settings object the loader takes.
		`subject` is what shows the result, as `mismatch` names it.
	**/
	public static function method(loader:PluginLoader, subject:String, name:String, attributes:Null<LoaderRecord>, privateClass:String->String,
			settingsObject:PluginSettingsParameter->PhpExpr, ?context:LoaderRecord):PhpMethod {
		final source = PluginPhpTarget.source(loader.location);
		final parameters:Array<PhpParameter> = [];
		final arguments:Array<PhpExpr> = [];
		function addRecord(record:LoaderRecord, prefix:String):Void {
			final values:Array<PhpExpr> = [];
			for (field in record.fields) {
				final variable = prefix + field.name;
				parameters.push(PhpParameter.named(PhpIdentifier.named(variable), field.type));
				values.push(PhpVar(variable));
			}
			arguments.push(PhpNew("\\" + record.className, values));
		}
		if (attributes != null) {
			addRecord(attributes, ATTRIBUTE_PREFIX);
		}
		if (context != null) {
			addRecord(context, CONTEXT_PREFIX);
		}
		for (parameter in loader.settings) {
			arguments.push(settingsObject(parameter));
		}
		final call = PhpStaticCall("\\" + privateClass(loader.className), loader.methodName, arguments);
		final isRecord = switch loader.result {
			case ResponseRecord(_): true;
			case ResponseValue(_) | ResponseStringEnum(_) | ResponseIntEnum(_) | ResponseRenderedContent | ResponseUrl | ResponseList(_): false;
		};
		final top = PhpVar(isRecord ? "record" : "result");
		final converted = PluginRestAdapter.convert(loader.result, top, true, 1, null, PhpNull, subject);
		final body:Array<PhpStmt> = [PhpLocal(isRecord ? "record" : "result",
			isRecord ? PhpCastArray(call) : call)].concat(converted.prepare).concat(switch converted.check {
				case null: [PhpReturn(top)];
				case check: [PhpIf(check, [PhpReturn(top)]), PhpReturn(PhpNull)];
			});
		final documentation = new PhpMethodDoc("Calls "
			+ loader.identity()
			+ " and rebuilds its result, "
			+ RestRules.responseSignature(loader.result, false)
			+ ", as plain PHP; null when a value does not match its declared type.",
			[], PhpDocType.union([docType(loader.result), PhpDocType.named(PhpQualifiedName.parse("null"))]), "The rebuilt result, or null.");
		return new PhpMethod(PhpPrivate, true, false, PhpIdentifier.named(name), parameters, source, PhpNullableType(PhpArrayType), body, null, documentation);
	}

	/** Whether a value of this type holds a post's rendered content (`ResponseRenderedContent`) or a link (`ResponseUrl`), as `kind` says. */
	public static function holds(response:PluginResponse, kind:PluginResponse):Bool {
		return switch response {
			case ResponseList(item): holds(item, kind);
			case ResponseRecord(fields): Lambda.exists(fields, field -> holds(field.type, kind));
			case _: response == kind;
		};
	}

	/** Whether a loader of the plan returns a `kind`, so the adapter needs `renderedMethod` or `urlMethod`. */
	public static function returns(plan:PluginPlan, kind:PluginResponse):Bool {
		return Lambda.exists(plan.loaders(), loader -> holds(loader.result, kind));
	}

	/**
		The adapter's helper through which each `ValidatedUrl` of a loader's
		result goes before markup writes it into `href` or `src`. The type is
		no proof there, since stock Haxe takes any `String` for one, so this is
		where the rule of `Url.literal` is checked (`UrlRule.PATTERN`), as a
		theme's template reader checks a permalink. White space around a URL is
		taken away. A URL that the rule refuses becomes `""`, which leaves the rest of the block as it is, and
		`_doing_it_wrong()` reports it, so that the author of the plugin learns
		why a link is empty. The report comes once in a request for each
		`place`, the field and the block or page, because a list can hold many.
		It never holds the text of the link, which a visitor may have written.
		A loader's own `""` is no link on purpose, so it is not reported.
	**/
	public static function urlMethod(plan:PluginPlan):PhpMethod {
		final url = PhpVar("url");
		final place = PhpVar("place");
		final checked = PhpVar("checked");
		final reported = PhpArrayRead(PhpVar("reported"), place);
		final refused = PhpBinop("&&", PhpBinop("&&", PhpBinop("===", PhpString(""), checked), PhpBinop("!==", PhpString(""), url)),
			PhpNot(PhpFunctionCall("isset", [reported])));
		final documentation = new PhpMethodDoc("A URL that markup may write as a link, or an empty string for any other text, such as a javascript: URL or //host.",
			[
			new PhpDocParameter(PhpIdentifier.named("url"), PhpDocType.mixed(), "The value that a loader returned as a link."),
			new PhpDocParameter(PhpIdentifier.named("place"), PhpDocType.string(), "The field and the block or page that shows it, for the report.")
		],
			PhpDocType.union([PhpDocType.string(), PhpDocType.named(PhpQualifiedName.parse("null"))]), "The URL, or null when the value is not a string.");
		return new PhpMethod(PhpPrivate, true, false, PhpIdentifier.named(PhpTargetRules.URL_METHOD), [
			PhpParameter.named(PhpIdentifier.named("url")),
			PhpParameter.named(PhpIdentifier.named("place"), PhpStringType)
		], PluginPhpTarget.source(plan.location), PhpNullableType(PhpStringType), [
			PhpIf(PhpNot(PhpFunctionCall("\\is_string", [url])), [PhpReturn(PhpNull)]),
			PhpStaticLocal("reported", PhpLongArray([])),
			PhpLocal("checked", PhpNullCoalesce(PhpFunctionCall("\\preg_replace", [PhpString(UrlRule.PATTERN), PhpString(""), url]), PhpString(""))),
			PhpIf(refused, [
				PhpAssign(reported, PhpBool(true)),
				PhpExprStmt(PhpFunctionCall("\\_doing_it_wrong", [
					PhpString(plan.php.namespace + "\\PrivateBridge::" + PhpTargetRules.URL_METHOD),
					// The escaping sniff counts the message as output; a place needs no escaping, so this changes no text.
					PhpBinop(".",
						PhpBinop(".", PhpString(plan.name + " (" + plan.slug + "): the loader gave a text that is not an allowed link for "),
							PhpFunctionCall("\\esc_html", [place])),
						PhpString("; the link is empty. An allowed link starts with https://, http://, mailto:, tel:, sms:, one /, ? or #, or is a PHP file such as index.php, and has no line break or double quote in it.")),
					PhpString(plan.version)
				]))
			]),
			PhpReturn(checked)
		], null, documentation);
	}

	/**
		The adapter's helper through which each `RenderedContent` of a loader's
		result goes before markup prints it as it is. Haxe's type is no proof of
		where the value comes from: a loader is stock Haxe, where a conversion, a
		cache or an extern makes one of any text. So the helper asks the
		private runtime whether `Posts.renderedContent` made this very text in
		this request, for a post that has a page of its own
		(`PhpRenderedContent`), and gives it as it is only then, and only on a
		page of the site. Everything else goes through `wp_kses_post`: any
		other text, and all content in the admin and in an answer of the REST
		API, which is where the editor's preview of a block comes from.
	**/
	public static function renderedMethod(plan:PluginPlan, privateClass:String->String):PhpMethod {
		final html = PhpVar("html");
		final trusted = PhpBinop("&&", PhpBinop("&&", PhpNot(PhpFunctionCall("\\is_admin", [])), PhpNot(PhpFunctionCall("\\wp_is_serving_rest_request", []))),
			PhpStaticCall("\\" + privateClass(PhpTargetRules.RENDERED_CLASS), PhpTargetRules.RENDERED_FUNCTION, [html]));
		final documentation = new PhpMethodDoc("The HTML of a post as a page of the site prints it, when WordPress rendered it in this request; any other text through wp_kses_post().",
			[
			new PhpDocParameter(PhpIdentifier.named("html"), PhpDocType.mixed(), "The value that a loader returned as rendered content.")
		],
			PhpDocType.union([PhpDocType.string(), PhpDocType.named(PhpQualifiedName.parse("null"))]), "The HTML, or null when the value is not a string.");
		return new PhpMethod(PhpPrivate, true, false, PhpIdentifier.named(PhpTargetRules.RENDERED_METHOD), [PhpParameter.named(PhpIdentifier.named("html"))],
			PluginPhpTarget.source(plan.location), PhpNullableType(PhpStringType), [
				PhpIf(PhpNot(PhpFunctionCall("\\is_string", [html])), [PhpReturn(PhpNull)]),
				PhpReturn(PhpTernary(trusted, html, PhpFunctionCall("\\wp_kses_post", [html])))
			], null, documentation);
	}

	/** The PHPDoc type of a rebuilt value: the array shape reflaxe.php declares for a record, a list of them, or a scalar. */
	public static function docType(response:PluginResponse):PhpDocType {
		return switch response {
			case ResponseValue(HookInt) | ResponseIntEnum(_): PhpDocType.integer();
			case ResponseValue(HookBool): PhpDocType.boolean();
			case ResponseValue(_) | ResponseStringEnum(_) | ResponseRenderedContent | ResponseUrl: PhpDocType.string();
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
			case ResponseValue(_) | ResponseStringEnum(_) | ResponseIntEnum(_) | ResponseRenderedContent | ResponseUrl | ResponseRecord(_): RestRules.responseSignature(response,
					false);
		};
	}
}
