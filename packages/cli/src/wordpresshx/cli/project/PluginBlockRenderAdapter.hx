package wordpresshx.cli.project;

import reflaxe.php.ir.PhpDocParameter;
import reflaxe.php.ir.PhpDocType;
import reflaxe.php.ir.PhpExpr;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpMethod;
import reflaxe.php.ir.PhpMethodDoc;
import reflaxe.php.ir.PhpParameter;
import reflaxe.php.ir.PhpSourceRange;
import reflaxe.php.ir.PhpStmt;
import reflaxe.php.ir.PhpType;
import reflaxe.php.ir.PhpVisibility;
import wordpresshx.cli.project.PluginBlockRender.PluginBlockAttribute;
import wordpresshx.plan.PhpTargetRules;
import wordpresshx.plan.PluginPlan;

/** Native `render_callback` adapter for one dynamic block. */
class PluginBlockRenderAdapter {
	/**
		The adapter's own parameter. Each attribute gets a local of its own
		name, so neither the macro nor the plan reader admits an attribute of
		this name or LOADED's (PhpTargetRules.BLOCK_RENDER_VARIABLES); settings
		objects are passed as expressions, not locals.
	**/
	static inline final ATTRIBUTES = PhpTargetRules.BLOCK_ATTRIBUTES_VARIABLE;

	/** The variable that holds the loader's rebuilt result. */
	static inline final LOADED = PhpTargetRules.BLOCK_LOADED_VARIABLE;

	/** `render` and the block's slug in PascalCase: `typed-cards/card` gets `renderCard`. */
	public static function methodName(blockName:String):String {
		return PhpTargetRules.renderMethod(blockName);
	}

	/**
		The private method that calls the block's loader with the checked
		attributes and the settings objects it takes (PluginLoaderAdapter),
		or null when the block has no loader. `privateClass` maps a Haxe
		class to its PHP class in the private runtime.
	**/
	public static function loaderMethod(plan:PluginPlan, blockName:String, render:PluginBlockRender, privateClass:String->String):Null<PhpMethod> {
		final loader = render.loader;
		if (loader == null) {
			return null;
		}
		final attributes = loader.attributesName == null ? null : {className: privateClass(render.attributesClass), fields: render.parameters};
		return PluginLoaderAdapter.method(loader, PhpTargetRules.loadMethod(blockName), attributes, privateClass,
			parameter -> PluginSettingsAdapter.instance(plan, parameter, privateClass));
	}

	/**
		The method WordPress calls as the block's `render_callback`.

		WordPress calls it with the block's attributes, after it has replaced
		each missing or schema-invalid attribute with its `block.json` default.
		The schema check is looser than the Haxe types: it accepts `"5"`,
		`2.0`, and integers wider than Haxe's 32-bit `Int` for an integer, and
		`"true"` or `1` for a boolean. Another caller can pass anything. So the
		adapter takes its argument loosely and, for each attribute, uses the
		`block.json` default when the key is missing or null and otherwise
		requires exactly the Haxe type (`PluginHookAdapter.matches`). When every
		attribute matches, it returns the render function's already-escaped
		markup. When one does not, it renders nothing, never a raw attribute
		value, and reports the call through `_doing_it_wrong()` (shown when
		WP_DEBUG is on).

		The render function takes the attributes as one record, which
		reflaxe.php represents as an array keyed by field name, so the adapter
		passes the checked values as one array in the record's field order.
		After it come the settings objects the plan records, each a record
		built from the stored settings (PluginSettingsAdapter.record). Every
		field is a String, Int or Bool that the adapter checked, so stored
		attributes can never fill a field of a brand type such as ServerMarkup
		(the macro refuses other field types).

		A block with a loader first calls it with the checked attributes,
		as an object of the attributes class in the private runtime
		(`privateClass`), through `loaderMethod`, and passes the rebuilt
		result after the attributes record. When the result does not match
		its declared type, the block renders nothing and the adapter reports
		it through `_doing_it_wrong()`, as for attributes that do not match.
		The loader's result holds no brand type either (the macro refuses
		every abstract but enum abstracts), so a value it read from WordPress,
		such as a post title, reaches markup only as String, and server HXX
		escapes it where markup writes it.
	**/
	public static function method(plan:PluginPlan, blockName:String, render:PluginBlockRender, markupClass:String,
			privateClass:Null<String->String>):PhpMethod {
		final source = PluginPhpTarget.source(plan.location);
		final name = methodName(blockName);
		final locals:Array<PhpStmt> = [
			for (parameter in render.parameters)
				PhpLocal(parameter.name, PhpNullCoalesce(PhpArrayRead(PhpVar(ATTRIBUTES), PhpString(parameter.name)), defaultValue(parameter)))
		];
		var matches:Null<PhpExpr> = null;
		for (parameter in render.parameters) {
			matches = PluginHookAdapter.typeCheck(matches, hookValue(parameter), PhpVar(parameter.name));
		}
		final record = PhpLongArray([
			for (parameter in render.parameters)
				{key: PhpString(parameter.name), value: PhpVar(parameter.name)}
		]);
		final settingsRecords = [for (parameter in render.settings) PluginSettingsAdapter.record(plan, parameter)];
		final loader = render.loader;
		final rendered:Array<PhpStmt> = if (loader == null) {
			[
				PhpReturn(PhpStaticCall("\\" + markupClass, render.methodName, [record].concat(settingsRecords)))
			];
		} else {
			if (privateClass == null) {
				throw new wordpresshx.cli.CliFailure("WPHX5200", "the loader of block " + blockName + " needs the private runtime", 6, "private-php-emission");
			}
			final loaded = PhpStaticCall("self", PhpTargetRules.loadMethod(blockName),
				loader.attributesName != null ? [for (parameter in render.parameters) PhpVar(parameter.name)] : []);
			[
				PhpLocal(LOADED, loaded),
				PhpIf(PhpBinop("!==", PhpNull, PhpVar(LOADED)), [
					PhpReturn(PhpStaticCall("\\" + markupClass, render.methodName, [record, PhpVar(LOADED)].concat(settingsRecords)))
				]),
				PhpExprStmt(PhpFunctionCall("\\_doing_it_wrong", [
					PhpString(plan.php.namespace + "\\PrivateBridge::" + methodName(blockName)),
					PhpString(PluginLoaderAdapter.mismatch(plan, loader, "block " + blockName, "it rendered nothing.")),
					PhpString(plan.version)
				])),
				PhpReturn(PhpString(""))
			];
		};
		final typed:Array<PhpStmt> = matches == null ? rendered : [PhpIf(matches, rendered)];
		final signature = "(" + [
			for (parameter in render.parameters)
				phpTypeName(parameter) + " $" + parameter.name
		].join(", ") + ")";
		final message = plan.name + " (" + plan.slug + "): block " + blockName + " received attributes that do not match " + signature
			+ "; it rendered nothing.";
		final body:Array<PhpStmt> = [
			PhpIf(PhpFunctionCall("\\is_array", [PhpVar(ATTRIBUTES)]), locals.concat(typed)),
			PhpExprStmt(PhpFunctionCall("\\_doing_it_wrong", [
				PhpString(plan.php.namespace + "\\PrivateBridge::" + name),
				PhpString(message),
				PhpString(plan.version)
			])),
			PhpReturn(PhpString(""))
		];
		final documentation = new PhpMethodDoc("Renders the block " + blockName + " with " + render.className + "." + render.methodName
			+ " when its attributes match " + signature + "; otherwise renders nothing.",
			[
				new PhpDocParameter(id(ATTRIBUTES), PhpDocType.mixed(), "Block attributes passed by WordPress.")
			]);
		return new PhpMethod(PhpPublic, true, false, id(name), [PhpParameter.named(id(ATTRIBUTES), null, false, false, PhpNull)], source, PhpStringType, body,
			null, documentation);
	}

	static function defaultValue(attribute:PluginBlockAttribute):PhpExpr {
		return switch attribute.value {
			case BlockString(value): PhpString(value);
			case BlockInt(value): PhpInt(value);
			case BlockBool(value): PhpBool(value);
		};
	}

	/** The attribute's type, which the hook adapter's checks share. */
	static function hookValue(attribute:PluginBlockAttribute):PluginHookValue {
		return switch attribute.value {
			case BlockString(_): HookString;
			case BlockInt(_): HookInt;
			case BlockBool(_): HookBool;
		};
	}

	static function phpTypeName(attribute:PluginBlockAttribute):String {
		return switch attribute.value {
			case BlockString(_): "string";
			case BlockInt(_): "int";
			case BlockBool(_): "bool";
		};
	}

	static function id(value:String):PhpIdentifier {
		return PhpIdentifier.named(value);
	}
}
