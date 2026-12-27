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
import wordpresshx.plan.PhpTargetRules;
import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.PluginPlanRules;

using wordpresshx.cli.project.PluginPlanTools;

/** Native public adapter method for one typed Haxe hook callback. */
class PluginHookAdapter {
	/** The adapter class's static flag that is true while one of its hook adapters reports a mismatch. */
	public static inline final REPORTING = "reporting";

	/**
		`private static bool $reporting = false;`, which the adapter class
		declares when one of its hook adapters can report a mismatch: when an
		adapter receives at least one hook argument (a callback that takes
		one, or one of `PostTypes.afterSave`, whose adapter checks the
		`WP_Post`), or the plugin has post meta, whose sanitize callbacks
		report too. `_doing_it_wrong()` fires hooks of its own (`doing_it_wrong_run`, and with `WP_DEBUG` translation,
		error and KSES filters), and other plugins listen to them. When one of
		those calls a hook adapter of this class with mismatched arguments
		again, the nested adapter skips its callback without a second report,
		so the report cannot repeat until PHP runs out of memory. A class
		without such an adapter declares nothing: PHPStan refuses a property
		that is never read.

		And `private static bool $saving_<callback> = false;` for each callback
		on a save action (`onSave`), true while it runs.
	**/
	public static function properties(plan:PluginPlan):Array<PhpProperty> {
		final reports = Lambda.exists(plan.callbacks(), callback -> plan.adapterArguments(callback).length > 0)
			|| Lambda.exists(plan.postTypes, postType -> postType.meta.length > 0);
		final names = (reports ? [REPORTING] : []).concat([
			for (callback in plan.callbacks())
				if (onSave(plan, callback)) savingFlag(callback)
		]);
		return [
			for (name in names)
				new PhpProperty(PhpPrivate, true, id(name), PhpBool(false), PhpBoolType)
		];
	}

	/**
		Whether WordPress calls the callback in each save of a post: on
		`save_post`, `save_post_<type>`, `wp_insert_post` or
		`wp_after_insert_post`. A callback that saves a post would run again
		for its own save, and again for that one, until PHP runs out of
		memory. So its adapter skips the calls that come while it runs, which
		is what PHP code does with `remove_action` around its write.
	**/
	static function onSave(plan:PluginPlan, callback:PluginHookCallback):Bool {
		return callback.returnType == HookVoid
			&& Lambda.exists(plan.hooks,
				hook -> hook.callback.identity() == callback.identity()
					&& (["save_post", "wp_insert_post", PluginPlanRules.AFTER_SAVE_HOOK].indexOf(hook.hookName) >= 0
						|| StringTools.startsWith(hook.hookName, "save_post_")));
	}

	/** The flag's name in the snake case that WordPress's coding standards ask for: `noteSave` gives `saving_note_save`, and `note_save` gives another name. */
	static function savingFlag(callback:PluginHookCallback):String {
		return "saving_" + ~/[A-Z]/g.map(StringTools.replace(callback.methodName, "_", "__"), letter -> "_" + letter.matched(0).toLowerCase());
	}

	/** The call of a callback of a save action, with its flag set until it returns or throws. */
	static function guarded(callback:PluginHookCallback, call:PhpStmt):Array<PhpStmt> {
		final saving = PhpStaticProperty("self", savingFlag(callback));
		return [
			PhpAssign(saving, PhpBool(true)),
			PhpTryCatch([call], "\\Throwable", "error", [PhpAssign(saving, PhpBool(false)), PhpThrow(PhpVar("error"))]),
			PhpAssign(saving, PhpBool(false))
		];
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
		(`properties`). The flag is cleared again when
		`_doing_it_wrong()` returns or throws, so a throwing error handler, as
		in a test run, does not silence later reports. Haxe callbacks keep their
		exact types.

		An `Int` hook argument may also arrive as its canonical decimal string
		(`hookIntCheck`): WordPress core passes many documented int arguments,
		such as database IDs and option values, as numeric strings. The callback
		gets `(int) $value`, so an `Int` filter's value that arrives as `'5'`
		leaves the adapter as the int 5.

		A `WP_Post` argument must be a `WP_Post` whose ID, as an int, is from 1
		to 2147483647, as a saved post's is. The callback gets a `HookPost`, the
		copy of its values that `hookPostClass` of the private runtime makes.

		The callback's settings parameters, after the hook's arguments, are not
		hook arguments: the adapter passes each one the settings object that
		`settingsObject` builds from the stored settings, and WordPress passes
		only the hook's arguments (accepted_args counts only those).

		The adapter of a `PostTypes.afterSave` callback, on
		`wp_after_insert_post`, which WordPress fires after a save of any post
		type, receives the `WP_Post` and returns at once, without a report, for
		a post whose `post_type` is not the registration's; any other value in
		its place is a mismatch.

		The adapter of a callback on a save action returns at once while that
		callback runs (`onSave`).

		An activation or deactivation callback that is not also a hook
		callback treats a missing argument as `false`, the default of
		`activate_plugin()` and `deactivate_plugins()`; `do_action()` passes a
		missing argument as `''`. After a failed activation, the Plugins
		screen fires `activate_<plugin>` again without the argument
		(`error_scrape` in wp-admin/plugins.php) to show the failure; the
		callback then runs and fails the same way, where a report of the
		missing argument would hide the original error.
	**/
	public static function method(plan:PluginPlan, callback:PluginHookCallback, privateClass:String, settingsObject:PluginSettingsParameter->PhpExpr,
			?hookPostClass:String):PhpMethod {
		final missingIsFalse = lifecycleOnly(plan, callback);
		final source = PluginPhpTarget.source(callback.location);
		// What WordPress passes, in order: the callback's parameters, and on the
		// hooks of PostTypes.saved, PostTypes.restSaved and PostTypes.afterSave
		// also an argument that no callback takes, a WP_Post that the callback
		// takes as its ID, and a WP_Post whose type the adapter checks.
		final hookParameters = plan.adapterArguments(callback);
		final postType = plan.afterSavePostType(callback);
		final taken = [for (argument in hookParameters) if (argument.parameter != null) argument];
		// callArguments lists the hook arguments first, in the order of
		// callback.parameters, then the settings objects. An Int hook argument
		// is passed as `(int) $name`, because hookIntCheck also accepts its
		// decimal string; a WP_Post is passed as a copy of its values, or its
		// variable holds its ID by then (postIds).
		final call = PhpStaticCall("\\" + privateClass, callback.methodName, [
			for (index => argument in callArguments(callback.parameters, callback.settings, settingsObject))
				index >= taken.length ? argument : switch taken[index].type {
					case ContractInt: PhpCastInt(argument);
					case ContractPost: hookPost(hookPostClass, argument);
					case _: argument;
				}
		]);
		final typedCall:PhpStmt = switch callback.returnType {
			case HookVoid: PhpExprStmt(call);
			case HookString: PhpReturn(PhpCastString(call));
			case HookInt: PhpReturn(PhpCastInt(call));
			case HookBool: PhpReturn(PhpCastBool(call));
			// reflaxe.php declares the markup method's native `string` return.
			case HookMarkup: PhpReturn(call);
			case HookWpPost: throw new wordpresshx.cli.CliFailure("WPHX5200", "a hook callback cannot return a WP_Post", 5, "private-php-emission");
		};
		final isFilter = callback.returnType != HookVoid;
		final saves = onSave(plan, callback);
		final calls = saves ? guarded(callback, typedCall) : [typedCall];
		final whileSaving:Array<PhpStmt> = saves ? [PhpIf(PhpStaticProperty("self", savingFlag(callback)), [PhpReturnVoid])] : [];
		if (hookParameters.length == 0) {
			return new PhpMethod(PhpPublic, true, false, id(callback.methodName), [], source, isFilter ? nativeType(callback.returnType) : PhpVoidType,
				whileSaving.concat(calls));
		}
		final parameters = [
			for (parameter in hookParameters)
				PhpParameter.named(id(parameter.name), null, false, false, missingIsFalse
					&& parameter.type == ContractBool ? PhpBool(false) : PhpNull)
		];
		// do_action() without arguments passes '': for a lifecycle-only adapter that is the missing flag, false.
		final missing:Array<PhpStmt> = [
			for (parameter in hookParameters)
				if (missingIsFalse && parameter.type == ContractBool) PhpIf(PhpBinop("===", PhpString(""), PhpVar(parameter.name)),
					[PhpAssign(PhpVar(parameter.name), PhpBool(false))])
		];
		// A WP_Post's variable takes its ID, or null for any other value, before the checks.
		final postIds:Array<PhpStmt> = [
			for (parameter in hookParameters)
				if (parameter.type == ContractPostId) PhpAssign(PhpVar(parameter.name),
					PhpTernary(PhpInstanceOf(PhpVar(parameter.name), "\\WP_Post"), PhpObjectProperty(PhpVar(parameter.name), "ID"), PhpNull))
		];
		var matches:Null<PhpExpr> = null;
		for (parameter in hookParameters) {
			matches = switch parameter.type {
				case ContractInt: hookIntCheck(matches, PhpVar(parameter.name));
				case ContractString: typeCheck(matches, HookString, PhpVar(parameter.name));
				case ContractBool: typeCheck(matches, HookBool, PhpVar(parameter.name));
				case ContractPost:
					// Cast, as PhpHookPosts reads it: PHPStan takes the ID for an int, as WordPress documents it, and refuses is_int().
					final id = PhpCastInt(PhpObjectProperty(PhpVar(parameter.name), "ID"));
					final post = isPost(parameter.name);
					idRange(matches == null ? post : PhpBinop("&&", matches, post), id);
				case ContractPostId: postIdCheck(matches, PhpVar(parameter.name));
				case ContractPostOfType: matches == null ? isPost(parameter.name) : PhpBinop("&&", matches, isPost(parameter.name));
				// WordPress passes it so that it can pass the arguments after it; no callback reads it.
				case ContractSkipped: matches;
			};
		}
		// wp_after_insert_post runs for every post type: a post of another type is not this callback's, and no mismatch.
		final otherType:Array<PhpStmt> = [
			for (parameter in hookParameters)
				if (parameter.type == ContractPostOfType && postType != null) returnForOtherType(parameter.name, postType)
		];
		final adapterName = plan.php.namespace + "\\PrivateBridge::" + callback.methodName;
		final arguments = "(" + [
			for (parameter in hookParameters)
				argumentTypeName(parameter.type) + " $" + parameter.name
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
		final matched:Array<PhpStmt> = isFilter ? calls : calls.concat([PhpReturnVoid]);
		final reportMismatch = PhpExprStmt(PhpFunctionCall("\\_doing_it_wrong", [PhpString(adapterName), PhpString(message), PhpString(plan.version)]));
		final reporting = PhpStaticProperty("self", REPORTING);
		final skip:PhpStmt = isFilter ? PhpReturn(PhpVar(hookParameters[0].name)) : PhpReturnVoid;
		// PHP's finally, written as a catch that clears the flag and rethrows.
		final body:Array<PhpStmt> = whileSaving.concat(missing).concat(postIds).concat(otherType).concat([
			PhpIf(matches, matched),
			PhpIf(reporting, [skip]),
			PhpAssign(reporting, PhpBool(true)),
			PhpTryCatch([reportMismatch], "\\Throwable", "error", [PhpAssign(reporting, PhpBool(false)), PhpThrow(PhpVar("error"))]),
			PhpAssign(reporting, PhpBool(false))
		]);
		if (isFilter) {
			body.push(PhpReturn(PhpVar(hookParameters[0].name)));
		}
		final documentation = new PhpMethodDoc("Calls "
			+ callback.methodName
			+ " when the hook passes "
			+ arguments
			+ (postType == null ? "" : " and the post's type is " + postType)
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
		`chain` (when not null) and a PHP condition that holds when `id`,
		the `ID` of the `WP_Post` that the hook passed or null for any other
		value, is an int from 1 to 2147483647, which the adapter passes to
		the callback as its post ID. WordPress declares `WP_Post::$ID` an int
		and `get_post()` casts it, but other code can build a `WP_Post` from
		a database row, whose ID is a string: that is refused, as are a post
		that is not saved (ID 0) and an ID beyond Haxe's `Int`.
	**/
	public static function postIdCheck(chain:Null<PhpExpr>, id:PhpExpr):PhpExpr {
		final isInt = PhpFunctionCall("\\is_int", [id]);
		return idRange(chain == null ? isInt : PhpBinop("&&", chain, isInt), id);
	}

	/** `chain`, and `id` from 1 to 2147483647. */
	static function idRange(chain:PhpExpr, id:PhpExpr):PhpExpr {
		final positive = PhpBinop("&&", chain, PhpBinop(">=", id, PhpInt(1)));
		return PhpBinop("&&", positive, PhpBinop("<=", id, PhpInt(WordPressRestArgument.INT32_MAXIMUM)));
	}

	/** The `HookPost` of the `WP_Post` in `post`. */
	static function hookPost(hookPostClass:Null<String>, post:PhpExpr):PhpExpr {
		if (hookPostClass == null) {
			throw new wordpresshx.cli.CliFailure("WPHX5200", "a hook callback takes a WP_Post without a private runtime", 5, "private-php-emission");
		}
		return PhpStaticCall("\\" + hookPostClass, PhpTargetRules.HOOK_POSTS_FUNCTION, [post]);
	}

	/** An argument's type as the adapter's report names it: `mixed` for one that no callback takes. */
	static function argumentTypeName(type:PluginContractValue):String {
		return switch type {
			case ContractString: "string";
			case ContractInt: "int";
			case ContractBool: "bool";
			case ContractPost | ContractPostId | ContractPostOfType: "WP_Post";
			case ContractSkipped: "mixed";
		};
	}

	/**
		`if ( $<name> instanceof \WP_Post && '<postType>' !== $<name>->post_type ) { return; }`:
		the adapter of `PostTypes.afterSave` leaves a post of another type alone.
	**/
	static function returnForOtherType(name:String, postType:String):PhpStmt {
		final otherType = PhpBinop("!==", PhpString(postType), PhpObjectProperty(PhpVar(name), "post_type"));
		return PhpIf(PhpBinop("&&", isPost(name), otherType), [PhpReturnVoid]);
	}

	/** `$<name> instanceof \WP_Post`. */
	static function isPost(name:String):PhpExpr {
		return PhpInstanceOf(PhpVar(name), "\\WP_Post");
	}

	/**
		`chain` (when not null) and a PHP condition that holds when a hook
		argument `value` is an `Int`: an int, or a string that is the canonical
		decimal form of one, which `(string) (int) $value === $value` proves.
		That accepts `'5'`, `'0'` and `'-7'` and refuses `'007'`, `'-0'`, `'+5'`,
		`' 5'`, `"5\n"`, `'1e3'`, `'5.0'`, `''`, `'0x1A'` and digits from other
		scripts, because PHP's `(int)` reads them as another number or as 0.
		`(int) $value` must then be within -2147483648..2147483647, as for an
		int in `typeCheck`; `(int)` turns a decimal string beyond PHP's own int
		range into another number, so it fails the comparison first.
		`method` passes `(int) $value` to the callback. Only hook arguments
		get this rule, because WordPress core passes documented int hook
		arguments as numeric strings; the REST and block render adapters keep
		`typeCheck`'s exact `Int`.
	**/
	public static function hookIntCheck(chain:Null<PhpExpr>, value:PhpExpr):PhpExpr {
		final canonical = PhpParenthesized(PhpBinop("&&", PhpFunctionCall("\\is_string", [value]), PhpBinop("===", PhpCastString(PhpCastInt(value)), value)));
		final checks = [
			PhpParenthesized(PhpBinop("||", PhpFunctionCall("\\is_int", [value]), canonical)),
			PhpBinop(">=", PhpCastInt(value), PhpInt(WordPressRestArgument.INT32_MINIMUM)),
			PhpBinop("<=", PhpCastInt(value), PhpInt(WordPressRestArgument.INT32_MAXIMUM))
		];
		var result = chain;
		for (check in checks) {
			result = result == null ? check : PhpBinop("&&", result, check);
		}
		return result;
	}

	/**
		`chain` (when not null) and a PHP condition that holds when `value` is
		exactly this Haxe type, as one flat `&&` chain. A Haxe `Int` is 32-bit,
		but a PHP int is 64-bit on the hosts WordPress runs on, so an int must
		also be within -2147483648..2147483647; a wider one is another type, as
		`"5"` is. The REST and block render adapters check values with this; the
		hook adapter too, except that it checks an `Int` with `hookIntCheck`.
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
			case HookVoid: throw new wordpresshx.cli.CliFailure("WPHX5200", "hook callback parameters cannot be Void", 5, "private-php-emission");
			case HookWpPost: throw new wordpresshx.cli.CliFailure("WPHX5200", "only a hook passes a WP_Post", 5, "private-php-emission");
			case HookMarkup: throw new wordpresshx.cli.CliFailure("WPHX5200", "hook callback parameters cannot be ServerMarkup", 5, "private-php-emission");
		};
		var result = chain;
		for (check in checks) {
			result = result == null ? check : PhpBinop("&&", result, check);
		}
		return result;
	}

	/** The hook names this callback is registered on, in first-registration order. */
	/**
		The hooks that call this adapter, as its mismatch report names them:
		each hook it is registered on, then `activate_<slug>/<slug>.php` or
		`deactivate_<slug>/<slug>.php` for the plugin's activation or
		deactivation callback (WordPress names the action after the plugin's
		folder and main file, which is the slug in a plugin built by wphx).
	**/
	static function hookNames(plan:PluginPlan, callback:PluginHookCallback):String {
		final names:Array<String> = [];
		for (hook in plan.hooks) {
			if (hook.callback.identity() == callback.identity() && names.indexOf(hook.hookName) < 0) {
				names.push(hook.hookName);
			}
		}
		final basename = plan.slug + "/" + plan.slug + ".php";
		for (lifecycle in [
			{callback: plan.lifecycle.activate, action: "activate_"},
			{callback: plan.lifecycle.deactivate, action: "deactivate_"}
		]) {
			final registered = lifecycle.callback;
			if (registered != null && registered.identity() == callback.identity()) {
				names.push(lifecycle.action + basename);
			}
		}
		return names.join(", ");
	}

	/** Whether the callback is the plugin's activation or deactivation callback and no hook callback. */
	static function lifecycleOnly(plan:PluginPlan, callback:PluginHookCallback):Bool {
		final identity = callback.identity();
		if (Lambda.exists(plan.hooks, hook -> hook.callback.identity() == identity)) {
			return false;
		}
		final activate = plan.lifecycle.activate;
		final deactivate = plan.lifecycle.deactivate;
		return (activate != null && activate.identity() == identity) || (deactivate != null && deactivate.identity() == identity);
	}

	static function nativeType(type:PluginHookValue):PhpType {
		return switch type {
			case HookString: PhpStringType;
			case HookInt: PhpIntType;
			case HookBool: PhpBoolType;
			case HookVoid: PhpVoidType;
			case HookWpPost: PhpNullableType(PhpObjectType);
			case HookMarkup: PhpStringType;
		};
	}

	static function id(value:String):PhpIdentifier {
		return PhpIdentifier.named(value);
	}
}
