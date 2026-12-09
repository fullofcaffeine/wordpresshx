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
import wordpresshx.cli.project.PluginEditorBuild.PluginEditorBlock;
import wordpresshx.plan.PluginPlan;

/** Native `render_callback` adapter for one dynamic block. */
class PluginBlockRenderAdapter {
	/**
		The adapter's own parameter. Attribute names have no underscore, so no
		attribute local can take this name; settings objects are passed as
		expressions, not locals.
	**/
	static inline final ATTRIBUTES = "block_attributes";

	/** `render` and the block's slug in PascalCase: `typed-cards/card` gets `renderCard`. */
	public static function methodName(block:PluginEditorBlock):String {
		return "render" + [
			for (part in block.slug.split("-"))
				if (part.length > 0) part.substr(0, 1).toUpperCase() + part.substr(1)
		].join("");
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

		After the attributes, the render function takes the settings objects
		the plan records for it; the adapter passes each one as a record built
		from the stored settings (PluginSettingsAdapter.record).
	**/
	public static function method(plan:PluginPlan, block:PluginEditorBlock, render:PluginBlockRender, markupClass:String,
			settings:Array<PluginSettingsParameter>):PhpMethod {
		final source = PluginPhpTarget.source(plan.location);
		final name = methodName(block);
		final locals:Array<PhpStmt> = [
			for (parameter in render.parameters)
				PhpLocal(parameter.name, PhpNullCoalesce(PhpArrayRead(PhpVar(ATTRIBUTES), PhpString(parameter.name)), defaultValue(parameter)))
		];
		var matches:Null<PhpExpr> = null;
		for (parameter in render.parameters) {
			matches = PluginHookAdapter.typeCheck(matches, hookValue(parameter), PhpVar(parameter.name));
		}
		final call = PhpReturn(PhpStaticCall("\\" + markupClass, render.methodName,
			[for (parameter in render.parameters) PhpVar(parameter.name)].concat([for (parameter in settings) PluginSettingsAdapter.record(plan, parameter)])));
		final typed:Array<PhpStmt> = matches == null ? [call] : [PhpIf(matches, [call])];
		final signature = "(" + [
			for (parameter in render.parameters)
				phpTypeName(parameter) + " $" + parameter.name
		].join(", ") + ")";
		final message = plan.name + " (" + plan.slug + "): block " + block.name + " received attributes that do not match " + signature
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
		final documentation = new PhpMethodDoc("Renders the block " + block.name + " with " + render.className + "." + render.methodName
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
