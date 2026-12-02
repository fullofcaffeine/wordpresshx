package wordpresshx.cli.project;

import reflaxe.php.ir.PhpArrayEntry;
import reflaxe.php.ir.PhpClosureCapture;
import reflaxe.php.ir.PhpDocParameter;
import reflaxe.php.ir.PhpDocType;
import reflaxe.php.ir.PhpExpr;
import reflaxe.php.ir.PhpFile;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpMethod;
import reflaxe.php.ir.PhpMethodDoc;
import reflaxe.php.ir.PhpParameter;
import reflaxe.php.ir.PhpProperty;
import reflaxe.php.ir.PhpQualifiedName;
import reflaxe.php.ir.PhpSourceRange;
import reflaxe.php.ir.PhpStmt;
import reflaxe.php.ir.PhpType;
import reflaxe.php.ir.PhpVisibility;
import wordpress.hx.compiler.php.profile.PluginBootstrapPlan;
import wordpress.hx.compiler.php.profile.PluginHeader;
import wordpress.hx.compiler.php.profile.WordPressBlockRegistration;
import wordpress.hx.compiler.php.profile.WordPressHookKind;
import wordpress.hx.compiler.php.profile.WordPressHookRegistration;
import wordpress.hx.compiler.php.profile.WordPressPhpPrinter;
import wordpress.hx.compiler.php.profile.WordPressPublicAdapterPlan;
import wordpress.hx.compiler.php.profile.WordPressPublicExport;
import wordpress.hx.compiler.php.profile.WordPressRestRouteRegistration;
import wordpress.hx.compiler.php.profile.Wp70PublicAdapterProfile;

/** Native public adapter and fail-closed loader for the plugin's typed hook callbacks. */
class PluginPrivatePhpProfile {
	static inline final POLYFILL_CONSTANT = "WORDPRESSHX_PRIVATE_POLYFILLS_V1_SHA256";

	public static function emit(plan:PluginPlan, runtime:PluginPrivateRuntime):Array<PluginEmittedFile> {
		if (!plan.hasPrivateRuntime()) {
			throw new wordpresshx.cli.CliFailure("WPHX5200", "private PHP profile requires at least one compiler-resolved hook callback", 6,
				"private-php-emission");
		}
		final header = new PluginHeader(plan.name, plan.description, plan.version, "7.0", "7.4", plan.author, plan.license, plan.slug);
		final bootstrap = new PluginBootstrapPlan(plan.slug, header, PhpQualifiedName.relative(plan.namespace), pluginSource(plan));
		final methods:Array<PhpMethod> = [for (callback in plan.callbacks()) adapterMethod(plan, callback, runtime)];
		final properties:Array<PhpProperty> = [];
		final hooks:Array<WordPressHookRegistration> = [
			for (hook in plan.hooks)
				new WordPressHookRegistration(hook.kind, hook.hookName, id(hook.callback.methodName), hook.priority, hook.acceptedArgs())
		];
		final restRoutes:Array<WordPressRestRouteRegistration> = [];
		final blocks:Array<WordPressBlockRegistration> = [];
		final exports:Array<WordPressPublicExport> = [];
		final adapter = new WordPressPublicAdapterPlan(bootstrap, id("PrivateBridge"), pluginSource(plan), properties, methods, hooks, restRoutes, blocks,
			exports);
		final artifact = new Wp70PublicAdapterProfile().emitPlugin(adapter);
		final loader = loaderSource(plan, runtime);
		final root = rootSource(bootstrap);
		return [
			for (file in artifact.files)
				new PluginEmittedFile(PublicNative, file.role, file.path,
					file.path == bootstrap.rootPath ? root : file.path == bootstrap.autoloadPath ? loader : file.source)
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
		when WP_DEBUG is on. Haxe callbacks keep their exact types.
	**/
	static function adapterMethod(plan:PluginPlan, callback:PluginHookCallback, runtime:PluginPrivateRuntime):PhpMethod {
		final source = PhpSourceRange.at(callback.sourcePath, callback.startLine, callback.startColumn, callback.endLine, callback.endColumn);
		final call = PhpStaticCall("\\" + runtime.identity.phpClass(callback.className), callback.methodName,
			[for (parameter in callback.parameters) PhpVar(parameter.name)]);
		final typedCall:PhpStmt = switch callback.returnType {
			case HookVoid: PhpExprStmt(call);
			case HookString: PhpReturn(PhpCastString(call));
			case HookInt: PhpReturn(PhpCastInt(call));
			case HookBool: PhpReturn(PhpCastBool(call));
		};
		final isFilter = callback.returnType != HookVoid;
		if (callback.parameters.length == 0) {
			return new PhpMethod(PhpPublic, true, false, id(callback.methodName), [], source, isFilter ? nativeType(callback.returnType) : PhpVoidType,
				[typedCall]);
		}
		final parameters = [
			for (parameter in callback.parameters)
				PhpParameter.named(id(parameter.name), null, false, false, PhpNull)
		];
		var matches:Null<PhpExpr> = null;
		for (parameter in callback.parameters) {
			final check = PhpFunctionCall(typeCheck(parameter.type), [PhpVar(parameter.name)]);
			matches = matches == null ? check : PhpBinop("&&", matches, check);
		}
		final adapterName = plan.namespace + "\\PrivateBridge::" + callback.methodName;
		final arguments = "(" + [
			for (parameter in callback.parameters)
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
		final body:Array<PhpStmt> = [
			PhpIf(matches, [typedCall]),
			PhpExprStmt(PhpFunctionCall("\\_doing_it_wrong", [PhpString(adapterName), PhpString(message), PhpString(plan.version)])),
			isFilter ? PhpReturn(PhpVar(callback.parameters[0].name)) : PhpReturnVoid
		];
		final documentation = new PhpMethodDoc("Calls "
			+ callback.methodName
			+ " when the hook passes "
			+ arguments
			+ (isFilter ? "; otherwise returns the first argument unchanged." : "; otherwise does nothing."),
			[
				for (parameter in callback.parameters)
					new PhpDocParameter(id(parameter.name), PhpDocType.mixed(), "Value passed by the hook caller.")
			], isFilter ? PhpDocType.mixed() : null,
			isFilter ? "The typed callback result, or the first argument unchanged." : null);
		return new PhpMethod(PhpPublic, true, false, id(callback.methodName), parameters, source, isFilter ? null : PhpVoidType, body, null, documentation);
	}

	static function typeCheck(type:PluginHookValue):String {
		return switch type {
			case HookString: "\\is_string";
			case HookInt: "\\is_int";
			case HookBool: "\\is_bool";
			case HookVoid: throw new wordpresshx.cli.CliFailure("WPHX5200", "hook callback parameters cannot be Void", 6, "private-php-emission");
		};
	}

	static function phpTypeName(type:PluginHookValue):String {
		return switch type {
			case HookString: "string";
			case HookInt: "int";
			case HookBool: "bool";
			case HookVoid: "void";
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
		};
	}

	static function rootSource(plan:PluginBootstrapPlan):String {
		final statements:Array<PhpStmt> = [
			PhpIf(PhpNot(PhpFunctionCall("defined", [PhpString("ABSPATH")])), [PhpReturnVoid]),
			PhpLocal("autoload_status", PhpRequire(PhpBinop(".", PhpMagicConst("__DIR__"), PhpString("/" + plan.autoloadPath)), true)),
			PhpIf(PhpBinop("||", PhpBinop("!==", PhpBool(true), PhpVar("autoload_status")),
				PhpNot(PhpFunctionCall("class_exists", [PhpString(plan.absoluteBootstrapClass), PhpBool(false)]))),
				[PhpReturnVoid]),
			PhpExprStmt(PhpStaticCall(plan.absoluteBootstrapClass, "boot", []))
		];
		return new WordPressPhpPrinter().printPluginRoot(plan.header, new PhpFile(plan.rootPath, null, false, [], statements)).source;
	}

	static function loaderSource(plan:PluginPlan, runtime:PluginPrivateRuntime):String {
		final polyfillFunctions:Array<PhpArrayEntry> = [
			for (name in ["mb_chr", "mb_ord", "mb_scrub", "str_starts_with"])
				{key: null, value: PhpString(name)}
		];
		final rejectOwned:Array<PhpStmt> = [
			PhpExprStmt(PhpFunctionCall("error_log", [
				PhpString("WPHX5201 WordPressHx private runtime rejected its global polyfill file.")
			])),
			PhpReturn(PhpBool(false))
		];
		final rejectMarker:Array<PhpStmt> = [
			PhpExprStmt(PhpFunctionCall("error_log", [
				PhpString("WPHX5201 WordPressHx private runtime rejected an incompatible global polyfill marker.")
			])),
			PhpReturn(PhpBool(false))
		];
		final statements:Array<PhpStmt> = [
			PhpLocal("polyfill_sha256", PhpString(runtime.polyfillSha256)),
			PhpLocal("owned_polyfill", PhpBinop(".", PhpMagicConst("__DIR__"), PhpString("/../private/wordpresshx/runtime/" + requiredPolyfillPath(runtime)))),
			PhpLocal("owned_polyfill_sha256",
				PhpTernary(PhpFunctionCall("is_file", [PhpVar("owned_polyfill")]),
					PhpFunctionCall("hash_file", [PhpString("sha256"), PhpVar("owned_polyfill")]), PhpBool(false))),
			PhpIf(PhpBinop("!==", PhpVar("owned_polyfill_sha256"), PhpVar("polyfill_sha256")), rejectOwned),
			PhpIf(PhpFunctionCall("defined", [PhpString(POLYFILL_CONSTANT)]), [
				PhpLocal("active_polyfill_sha256", PhpFunctionCall("constant", [PhpString(POLYFILL_CONSTANT)])),
				PhpIf(PhpBinop("!==", PhpVar("active_polyfill_sha256"), PhpVar("polyfill_sha256")), rejectMarker)
			]),
			PhpLocal("polyfill_functions", PhpLongArray(polyfillFunctions)),
			PhpForeach(PhpVar("polyfill_functions"), "polyfill_function", [
				PhpIf(PhpNot(PhpFunctionCall("function_exists", [PhpVar("polyfill_function")])), [PhpContinue]),
				PhpLocal("reflection", PhpNew("\\ReflectionFunction", [PhpVar("polyfill_function")])),
				PhpIf(PhpMethodCall(PhpVar("reflection"), "isInternal", []), [PhpContinue]),
				PhpLocal("declaring_file", PhpMethodCall(PhpVar("reflection"), "getFileName", [])),
				PhpLocal("declaring_sha256",
					PhpTernary(PhpBinop("&&", PhpFunctionCall("is_string", [PhpVar("declaring_file")]), PhpFunctionCall("is_file", [PhpVar("declaring_file")])),
						PhpFunctionCall("hash_file", [PhpString("sha256"), PhpVar("declaring_file")]), PhpBool(false))),
				PhpIf(PhpBinop("!==", PhpVar("declaring_sha256"), PhpVar("polyfill_sha256")), [
					PhpExprStmt(PhpFunctionCall("error_log", [
						PhpBinop(".", PhpString("WPHX5201 WordPressHx private runtime rejected incompatible global function "),
							PhpBinop(".", PhpVar("polyfill_function"), PhpString(".")))
					])),
					PhpReturn(PhpBool(false))
				])
			]),
			PhpIf(PhpNot(PhpFunctionCall("defined", [PhpString(POLYFILL_CONSTANT)])),
				[
					PhpExprStmt(PhpFunctionCall("define", [PhpString(POLYFILL_CONSTANT), PhpVar("polyfill_sha256")]))
				]),
			PhpRequireOnce(PhpVar("owned_polyfill")),
			PhpLocal("class_map", PhpRequire(PhpBinop(".", PhpMagicConst("__DIR__"), PhpString("/../private/wordpresshx/classmap.php")), false)),
			PhpIf(PhpNot(PhpFunctionCall("is_array", [PhpVar("class_map")])), [
				PhpExprStmt(PhpFunctionCall("error_log", [PhpString("WPHX5202 WordPressHx private runtime rejected its class map.")])),
				PhpReturn(PhpBool(false))
			]),
			PhpLocal("autoload_registered", PhpFunctionCall("spl_autoload_register", [
				PhpClosure([PhpParameter.named(id("class_name"), PhpStringType)], [new PhpClosureCapture(id("class_map"))], [
					PhpIf(PhpFunctionCall("isset", [PhpArrayRead(PhpVar("class_map"), PhpVar("class_name"))]),
						[PhpRequireOnce(PhpArrayRead(PhpVar("class_map"), PhpVar("class_name")))])
				], true, PhpVoidType),
				PhpBool(true),
				PhpBool(false)
			])),
			PhpIf(PhpBinop("!==", PhpBool(true), PhpVar("autoload_registered")), [
				PhpExprStmt(PhpFunctionCall("error_log",
					[
						PhpString("WPHX5202 WordPressHx private runtime could not register its class map.")
					])),
				PhpReturn(PhpBool(false))
			]),
			includePublic("/Bootstrap.php"),
			includePublic("/PrivateBridge.php"),
			includePublic("/register-adapters.php"),
			PhpReturn(PhpBool(true))
		];
		return new WordPressPhpPrinter().print(new PhpFile("includes/autoload.php", null, true, [], statements)).source;
	}

	static function requiredPolyfillPath(runtime:PluginPrivateRuntime):String {
		for (file in runtime.files) {
			if (file.lane == PrivateRuntime && StringTools.endsWith(file.relativePath, "/_polyfills.php")) {
				return file.relativePath.substr("private/wordpresshx/runtime/".length);
			}
		}
		throw new wordpresshx.cli.CliFailure("WPHX5200", "private PHP package lost its admitted polyfill path", 6, "private-php-emission");
	}

	static function includePublic(path:String):PhpStmt {
		return PhpRequireOnce(PhpBinop(".", PhpMagicConst("__DIR__"), PhpString(path)));
	}

	static function pluginSource(plan:PluginPlan):PhpSourceRange {
		return PhpSourceRange.at(plan.sourcePath, plan.startLine, plan.startColumn, plan.endLine, plan.endColumn);
	}

	static function id(value:String):PhpIdentifier {
		return PhpIdentifier.named(value);
	}
}
