package wordpresshx.cli.project;

import reflaxe.php.ir.PhpDocParameter;
import reflaxe.php.ir.PhpDocType;
import reflaxe.php.ir.PhpExpr;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpMethod;
import reflaxe.php.ir.PhpMethodDoc;
import reflaxe.php.ir.PhpParameter;
import reflaxe.php.ir.PhpProperty;
import reflaxe.php.ir.PhpSourceRange;
import reflaxe.php.ir.PhpStmt;
import reflaxe.php.ir.PhpType;
import reflaxe.php.ir.PhpVisibility;
import wordpress.hx.compiler.php.profile.WordPressRestArgument;
import wordpresshx.plan.PluginPlan;

using wordpresshx.cli.project.PluginPlanTools;

/** Native public adapter method for one typed Haxe hook callback. */
class PluginHookAdapter {
	/** The adapter class's static flag that is true while one of its hook adapters reports a mismatch. */
	static inline final REPORTING = "reporting";

	/**
		`private static bool $reporting = false;`, which the adapter class
		declares when one of its hook adapters can report a mismatch: when a
		callback takes at least one hook argument. `_doing_it_wrong()` fires
		hooks of its own (`doing_it_wrong_run`, and with `WP_DEBUG` translation,
		error and KSES filters), and other plugins listen to them. When one of
		those calls a hook adapter of this class with mismatched arguments
		again, the nested adapter skips its callback without a second report,
		so the report cannot repeat until PHP runs out of memory. A class
		without such an adapter declares nothing: PHPStan refuses a property
		that is never read.
	**/
	public static function reportingProperties(plan:PluginPlan):Array<PhpProperty> {
		for (callback in plan.callbacks()) {
			if (callback.parameters.length > 0) {
				return [new PhpProperty(PhpPrivate, true, id(REPORTING), PhpBool(false), PhpBoolType)];
			}
		}
		return [];
	}

	/**
		One public static adapter method per Haxe callback.

		WordPress core passes each reviewed hook its documented argument types,
		but themes and plugins also call `apply_filters('the_title', $title)`
		with fewer arguments or with null. Native parameter types would turn
		those calls into fatal ArgumentCountError or TypeError. So the adapter
		accepts its arguments loosely (no native types, null defaults) and
		checks each one against the callback's exact Haxe type. When all match,
		it calls the typed Haxe method. When one is missing or has another
		type, a filter returns its first argument unchanged, as WordPress would
		without this filter, and an action does nothing. Either way it reports
		the mismatch through `_doing_it_wrong()`, which WordPress shows only
		when WP_DEBUG is on, unless the class is already reporting one
		(`reportingProperties`). The flag is cleared again when
		`_doing_it_wrong()` returns or throws, so a throwing error handler, as
		in a test run, does not silence later reports. Haxe callbacks keep their
		exact types.

		The callback's settings parameters, after the hook's arguments, are not
		hook arguments: the adapter passes each one the settings object that
		`settingsObject` builds from the stored settings, and WordPress passes
		only the hook's arguments (accepted_args counts only those).
	**/
	public static function method(plan:PluginPlan, callback:PluginHookCallback, privateClass:String,
			settingsObject:PluginSettingsParameter->PhpExpr):PhpMethod {
		final source = PluginPhpTarget.source(callback.location);
		final call = PhpStaticCall("\\" + privateClass, callback.methodName, callArguments(callback.parameters, callback.settings, settingsObject));
		final hookParameters = callback.parameters;
		final typedCall:PhpStmt = switch callback.returnType {
			case HookVoid: PhpExprStmt(call);
			case HookString: PhpReturn(PhpCastString(call));
			case HookInt: PhpReturn(PhpCastInt(call));
			case HookBool: PhpReturn(PhpCastBool(call));
			// reflaxe.php declares the markup method's native `string` return.
			case HookMarkup: PhpReturn(call);
		};
		final isFilter = callback.returnType != HookVoid;
		if (hookParameters.length == 0) {
			return new PhpMethod(PhpPublic, true, false, id(callback.methodName), [], source, isFilter ? nativeType(callback.returnType) : PhpVoidType,
				[typedCall]);
		}
		final parameters = [
			for (parameter in hookParameters)
				PhpParameter.named(id(parameter.name), null, false, false, PhpNull)
		];
		var matches:Null<PhpExpr> = null;
		for (parameter in hookParameters) {
			matches = typeCheck(matches, parameter.type, PhpVar(parameter.name));
		}
		final adapterName = plan.php.namespace + "\\PrivateBridge::" + callback.methodName;
		final arguments = "(" + [
			for (parameter in hookParameters)
				phpTypeName(parameter.type) + " $" + parameter.name
		].join(", ") + ")";
		final message = plan.name
			+ " ("
			+ plan.slug
			+ "): "
			+ hookNames(plan, callback)
			+ " passed arguments that do not match "
			+ arguments
			+ "; "
			+ callback.methodName
			+ (isFilter ? " was skipped and the first argument was returned unchanged." : " was skipped.");
		// The matching path must leave the method in both cases, so the
		// mismatch report below runs only when the type check fails.
		final matched:Array<PhpStmt> = isFilter ? [typedCall] : [typedCall, PhpReturnVoid];
		final reportMismatch = PhpExprStmt(PhpFunctionCall("\\_doing_it_wrong", [PhpString(adapterName), PhpString(message), PhpString(plan.version)]));
		final reporting = PhpStaticProperty("self", REPORTING);
		final skip:PhpStmt = isFilter ? PhpReturn(PhpVar(hookParameters[0].name)) : PhpReturnVoid;
		// PHP's finally, written as a catch that clears the flag and rethrows.
		final body:Array<PhpStmt> = [
			PhpIf(matches, matched),
			PhpIf(reporting, [skip]),
			PhpAssign(reporting, PhpBool(true)),
			PhpTryCatch([reportMismatch], "\\Throwable", "error", [PhpAssign(reporting, PhpBool(false)), PhpThrow(PhpVar("error"))]),
			PhpAssign(reporting, PhpBool(false))
		];
		if (isFilter) {
			body.push(PhpReturn(PhpVar(hookParameters[0].name)));
		}
		final documentation = new PhpMethodDoc("Calls "
			+ callback.methodName
			+ " when the hook passes "
			+ arguments
			+ (isFilter ? "; otherwise returns the first argument unchanged." : "; otherwise does nothing."),
			[
				for (parameter in hookParameters)
					new PhpDocParameter(id(parameter.name), PhpDocType.mixed(), "Value passed by the hook caller.")
			], isFilter ? PhpDocType.mixed() : null,
			isFilter ? "The typed callback result, or the first argument unchanged." : null);
		return new PhpMethod(PhpPublic, true, false, id(callback.methodName), parameters, source, isFilter ? null : PhpVoidType, body, null, documentation);
	}

	/**
		The arguments of a call to a typed Haxe method: each WordPress value's
		adapter variable, then each settings object that `settingsObject`
		builds (PluginSettingsAdapter.instance or record). The hook, REST, and
		block render adapters all pass settings with this.
	**/
	public static function callArguments(parameters:Array<PluginHookParameter>, settings:Array<PluginSettingsParameter>,
			settingsObject:PluginSettingsParameter->PhpExpr):Array<PhpExpr> {
		return [for (parameter in parameters) PhpVar(parameter.name)].concat([for (parameter in settings) settingsObject(parameter)]);
	}

	/**
		`chain` (when not null) and a PHP condition that holds when `value` is
		exactly this Haxe type, as one flat `&&` chain. A Haxe `Int` is 32-bit,
		but a PHP int is 64-bit on the hosts WordPress runs on, so an int must
		also be within -2147483648..2147483647; a wider one is another type, as
		`"5"` is. The hook, REST, and block render adapters all check values
		with this.
	**/
	public static function typeCheck(chain:Null<PhpExpr>, type:PluginHookValue, value:PhpExpr):PhpExpr {
		final checks = switch type {
			case HookString: [PhpFunctionCall("\\is_string", [value])];
			case HookInt: [
					PhpFunctionCall("\\is_int", [value]),
					PhpBinop(">=", value, PhpInt(WordPressRestArgument.INT32_MINIMUM)),
					PhpBinop("<=", value, PhpInt(WordPressRestArgument.INT32_MAXIMUM))
				];
			case HookBool: [PhpFunctionCall("\\is_bool", [value])];
			case HookVoid: throw new wordpresshx.cli.CliFailure("WPHX5200", "hook callback parameters cannot be Void", 6, "private-php-emission");
			case HookMarkup: throw new wordpresshx.cli.CliFailure("WPHX5200", "hook callback parameters cannot be ServerMarkup", 6, "private-php-emission");
		};
		var result = chain;
		for (check in checks) {
			result = result == null ? check : PhpBinop("&&", result, check);
		}
		return result;
	}

	static function phpTypeName(type:PluginHookValue):String {
		return switch type {
			case HookString: "string";
			case HookInt: "int";
			case HookBool: "bool";
			case HookVoid: "void";
			case HookMarkup: "string";
		};
	}

	/** The hook names this callback is registered on, in first-registration order. */
	static function hookNames(plan:PluginPlan, callback:PluginHookCallback):String {
		final names:Array<String> = [];
		for (hook in plan.hooks) {
			if (hook.callback.identity() == callback.identity() && names.indexOf(hook.hookName) < 0) {
				names.push(hook.hookName);
			}
		}
		return names.join(", ");
	}

	static function nativeType(type:PluginHookValue):PhpType {
		return switch type {
			case HookString: PhpStringType;
			case HookInt: PhpIntType;
			case HookBool: PhpBoolType;
			case HookVoid: PhpVoidType;
			case HookMarkup: PhpStringType;
		};
	}

	static function id(value:String):PhpIdentifier {
		return PhpIdentifier.named(value);
	}
}
