package wordpresshx.cli.project;

import reflaxe.php.ir.PhpArrayEntry;
import reflaxe.php.ir.PhpClosureCapture;
import reflaxe.php.ir.PhpExpr;
import reflaxe.php.ir.PhpFile;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpMethod;
import reflaxe.php.ir.PhpParameter;
import reflaxe.php.ir.PhpProperty;
import reflaxe.php.ir.PhpQualifiedName;
import reflaxe.php.ir.PhpSourceRange;
import reflaxe.php.ir.PhpStmt;
import reflaxe.php.ir.PhpVisibility;
import wordpress.hx.compiler.php.profile.PluginBootstrapPlan;
import wordpress.hx.compiler.php.profile.WordPressBlockRegistration;
import wordpress.hx.compiler.php.profile.WordPressHookKind;
import wordpress.hx.compiler.php.profile.WordPressHookRegistration;
import wordpress.hx.compiler.php.profile.WordPressPhpPrinter;
import wordpress.hx.compiler.php.profile.WordPressPublicAdapterArtifact;
import wordpress.hx.compiler.php.profile.WordPressPublicAdapterPlan;
import wordpress.hx.compiler.php.profile.WordPressPublicExport;
import wordpress.hx.compiler.php.profile.WordPressRestRouteRegistration;
import wordpress.hx.compiler.php.profile.Wp70PublicAdapterProfile;
import wordpresshx.cli.project.PluginMarkupCompiler.PluginMarkupCompilation;
import wordpresshx.plan.PhpTargetRules;
import wordpresshx.plan.PluginPlan;

using wordpresshx.cli.project.PluginPlanTools;

/**
	Native public adapter for the plugin's typed hook callbacks, REST routes,
	blocks, admin notices, and admin pages. Hook callbacks and route handlers are Haxe code, so they also
	need the fail-closed loader of the private runtime; a plugin with blocks
	only needs no private runtime. Callbacks of the markup package call the
	reflaxe.php classes, each of which the loader requires on its first use.
**/
class PluginPrivatePhpProfile {
	static inline final POLYFILL_CONSTANT = "WORDPRESSHX_PRIVATE_POLYFILLS_V1_SHA256";
	static inline final HAXE_ERROR_HANDLER_CONSTANT = "HAXE_CUSTOM_ERROR_HANDLER";

	public static function emit(plan:PluginPlan, runtime:Null<PluginPrivateRuntime>, blocks:Array<WordPressBlockRegistration>,
			markup:Null<PluginMarkupCompilation>, renderMethods:Array<PhpMethod>):Array<PluginEmittedFile> {
		if (plan.hasPrivateRuntime() != (runtime != null)
			|| ((plan.markupCallbacks().length > 0 || plan.introPages().length > 0 || plan.markupNotices().length > 0 || plan.adminPages.length > 0)
				&& markup == null)
			|| (runtime == null && !plan.hasEditorScript() && markup == null)) {
			throw new wordpresshx.cli.CliFailure("WPHX5200",
				"public adapter requires compiler-resolved hook callbacks, route handlers, or sanitize callbacks with their private runtime, a markup package, or an editor script",
				5, "private-php-emission");
		}
		final header = PluginPhpTarget.header(plan);
		final bootstrap = new PluginBootstrapPlan(plan.slug, header, PluginPhpTarget.namespace(plan), pluginSource(plan));
		final methods:Array<PhpMethod> = [];
		for (callback in plan.callbacks()) {
			final target = if (callback.returnType == HookMarkup && markup != null) {
				PluginMarkupCompiler.phpClass(markup, callback.className);
			} else if (callback.returnType != HookMarkup && runtime != null) {
				runtime.identity.phpClass(callback.className);
			} else {
				throw new wordpresshx.cli.CliFailure("WPHX5200", "hook callback " + callback.identity() + " has no compiled lane", 5, "private-php-emission");
			};
			final settingsObject = callback.returnType == HookMarkup ? PluginSettingsAdapter.record.bind(plan) : (parameter ->
				PluginSettingsAdapter.instance(plan, parameter, privateClass(runtime)));
			methods.push(PluginHookAdapter.method(plan, callback, target, settingsObject,
				runtime == null ? null : runtime.identity.phpClass(PhpTargetRules.HOOK_POSTS_CLASS)));
		}
		if (runtime != null) {
			for (handler in plan.routeHandlers()) {
				methods.push(PluginRestAdapter.handlerMethod(plan, handler, runtime.identity.phpClass,
					parameter -> PluginSettingsAdapter.instance(plan, parameter, runtime.identity.phpClass)));
			}
			if (PluginRestAdapter.answersArrays(plan)) {
				methods.push(PluginRestAdapter.itemsMethod("\\" + runtime.identity.phpClass(PluginRestAdapter.ARRAY_CLASS), pluginSource(plan)));
			}
			if (PluginLoaderAdapter.returns(plan, ResponseRenderedContent)) {
				methods.push(PluginLoaderAdapter.renderedMethod(plan, runtime.identity.phpClass));
			}
			if (PluginLoaderAdapter.returns(plan, ResponseUrl)) {
				methods.push(PluginLoaderAdapter.urlMethod(plan));
			}
			for (method in PluginSettingsAdapter.methods(plan, runtime.identity.phpClass, className -> markupClass(markup, className))) {
				methods.push(method);
			}
			for (method in PluginContentAdapter.methods(plan, runtime.identity.phpClass)) {
				methods.push(method);
			}
			for (method in PluginAdminPageAdapter.methods(plan, runtime.identity.phpClass, className -> markupClass(markup, className))) {
				methods.push(method);
			}
		}
		for (method in PluginNoticeAdapter.methods(plan, runtime == null ? null : runtime.identity.phpClass, className -> markupClass(markup, className))) {
			methods.push(method);
		}
		for (capability in plan.capabilities()) {
			methods.push(PluginRestAdapter.permissionMethod(capability, pluginSource(plan)));
		}
		for (method in PluginAbilityAdapter.methods(plan)) {
			methods.push(method);
		}
		for (method in PluginEditorScriptAdapter.methods(plan, pluginSource(plan))) {
			methods.push(method);
		}
		// A render adapter, and a block loader's method, is named after its block, so it can
		// meet a Haxe method name; PHP method names are case-insensitive.
		final taken = [for (method in methods) method.name.value.toLowerCase() => true];
		for (method in renderMethods) {
			if (taken.exists(method.name.value.toLowerCase())) {
				throw new wordpresshx.cli.CliFailure("WPHX3506",
					"the adapter method " + method.name.value + " of the plugin's dynamic block has the same PHP name as another adapter method", 6,
					"php-emission", null, ["Rename the hook callback, route handler, or settings page that uses this name."]);
			}
			taken.set(method.name.value.toLowerCase(), true);
			methods.push(method);
		}
		final properties:Array<PhpProperty> = PluginHookAdapter.properties(plan);
		final hooks:Array<WordPressHookRegistration> = [
			for (hook in plan.hooks)
				new WordPressHookRegistration(hookKind(hook.kind), hook.hookName, id(hook.callback.methodName), hook.priority, plan.acceptedArgs(hook))
		].concat(PluginSettingsAdapter.registrations(plan))
			.concat(PluginContentAdapter.registrations(plan))
			.concat(PluginNoticeAdapter.registrations(plan))
			.concat(PluginAbilityAdapter.registrations(plan))
			.concat(PluginAdminPageAdapter.registrations(plan))
			.concat(PluginEditorScriptAdapter.registrations(plan));
		final restRoutes:Array<WordPressRestRouteRegistration> = [for (route in plan.routes) PluginRestAdapter.registration(route)];
		final exports:Array<WordPressPublicExport> = [];
		final adapter = new WordPressPublicAdapterPlan(bootstrap, id("PrivateBridge"), pluginSource(plan), properties, methods, hooks, restRoutes, blocks,
			exports);
		final artifact = new Wp70PublicAdapterProfile().emitPlugin(adapter);
		if (runtime == null) {
			if (markup != null && PluginMarkupCompiler.needsMbstring(markup)) {
				return startedFiles(plan, bootstrap, adapter, artifact, markup, mbstringSource(plan));
			}
			final markupLoader = markup == null ? null : markupLoaderSource(markup);
			return [
				for (file in artifact.files)
					new PluginEmittedFile(PublicNative, file.role,
						file.path, markupLoader != null && file.path == bootstrap.autoloadPath ? markupLoader : file.source)
			];
		}
		final files = startedFiles(plan, bootstrap, adapter, artifact, markup, runtimeSource(plan, runtime));
		final uninstall = PluginUninstallAdapter.source(plan, adapter.absoluteAdapterClass);
		if (uninstall != null) {
			files.push(new PluginEmittedFile(PublicNative, "uninstall", PluginUninstallAdapter.PATH, uninstall));
		}
		return files;
	}

	/** The adapter files of a plugin that starts through `includes/runtime.php`, whose PHP is `start`, and may refuse to. */
	static function startedFiles(plan:PluginPlan, bootstrap:PluginBootstrapPlan, adapter:WordPressPublicAdapterPlan, artifact:WordPressPublicAdapterArtifact,
			markup:Null<PluginMarkupCompilation>, start:String):Array<PluginEmittedFile> {
		final loader = loaderSource(markup);
		final root = rootSource(plan, bootstrap, adapter.absoluteAdapterClass);
		final files = [
			for (file in artifact.files)
				new PluginEmittedFile(PublicNative, file.role, file.path,
					file.path == bootstrap.rootPath ? root : file.path == bootstrap.autoloadPath ? loader : file.source)
		];
		files.push(new PluginEmittedFile(PublicNative, "runtime", PluginPhpTarget.RUNTIME_PATH, start));
		return files;
	}

	/** The private runtime's PHP class of a Haxe class; a plugin with settings always has a private runtime. */
	static function privateClass(runtime:Null<PluginPrivateRuntime>):String->String {
		if (runtime == null) {
			throw new wordpresshx.cli.CliFailure("WPHX5200", "a settings object needs the private runtime", 5, "private-php-emission");
		}
		return runtime.identity.phpClass;
	}

	/** The reflaxe.php class of a markup-package class that a settings page intro or an admin notice names. */
	static function markupClass(markup:Null<PluginMarkupCompilation>, className:String):String {
		if (markup == null) {
			throw new wordpresshx.cli.CliFailure("WPHX5200", "markup function class " + className + " has no compiled markup package", 5,
				"private-php-emission");
		}
		return PluginMarkupCompiler.phpClass(markup, className);
	}

	/**
		The main plugin file: it loads the plugin through its loader, and when
		the loader started the private runtime, registers the plugin's
		activation and deactivation callbacks against this file, as
		`register_activation_hook` requires, and boots. When the runtime
		cannot start, the loader registered an activation callback that
		refuses the activation with the reason instead.
	**/
	static function rootSource(plan:PluginPlan, bootstrap:PluginBootstrapPlan, adapterClass:String):String {
		final statements:Array<PhpStmt> = [
			PhpIf(PhpNot(PhpFunctionCall("defined", [PhpString("ABSPATH")])), [PhpReturnVoid]),
			PhpLocal("autoload_status", PhpRequire(PhpBinop(".", PhpMagicConst("__DIR__"), PhpString("/" + bootstrap.autoloadPath)), true)),
			PhpIf(PhpBinop("||", PhpBinop("!==", PhpBool(true), PhpVar("autoload_status")),
				PhpNot(PhpFunctionCall("class_exists", [PhpString(bootstrap.absoluteBootstrapClass), PhpBool(false)]))),
				[PhpReturnVoid])
		];
		// The post types are registered, and their URLs flushed, before the plugin's own
		// activation callback runs, which may create posts of them; they stay registered
		// until after its deactivation callback.
		final postTypeMethods = PhpTargetRules.postTypeRegistrationMethods();
		final registrations = [
			{
				method: plan.postTypes.length == 0 && plan.taxonomies.length == 0 ? null : postTypeMethods[1],
				register: "register_activation_hook"
			},
			{method: plan.lifecycle.activate == null ? null : plan.lifecycle.activate.methodName, register: "register_activation_hook"},
			{method: plan.lifecycle.deactivate == null ? null : plan.lifecycle.deactivate.methodName, register: "register_deactivation_hook"},
			{
				method: plan.postTypes.length == 0 && plan.taxonomies.length == 0 ? null : postTypeMethods[2],
				register: "register_deactivation_hook"
			}
		];
		for (registration in registrations) {
			final method = registration.method;
			if (method != null) {
				statements.push(PhpExprStmt(PhpFunctionCall(registration.register, [
					PhpMagicConst("__FILE__"),
					PhpCallableArray(PhpClassConst(adapterClass, "class"), id(method))
				])));
			}
		}
		statements.push(PhpExprStmt(PhpStaticCall(bootstrap.absoluteBootstrapClass, "boot", [])));
		return new WordPressPhpPrinter().printPluginRoot(bootstrap.header, new PhpFile(bootstrap.rootPath, null, false, [], statements)).source;
	}

	/** The loader of a plugin without a private runtime: the class list of its markup, then the public adapter files. */
	static function markupLoaderSource(markup:PluginMarkupCompilation):String {
		final statements = PluginMarkupCompiler.classLoader(PluginMarkupCompiler.classFiles(markup)).concat([
			includePublic("/Bootstrap.php"),
			includePublic("/PrivateBridge.php"),
			includePublic("/register-adapters.php")
		]);
		return new WordPressPhpPrinter().print(new PhpFile("includes/autoload.php", null, true, [], statements)).source;
	}

	/**
		`includes/runtime.php` of a plugin without a private runtime whose
		markup calls `mb_convert_case`: it returns true where PHP has the
		mbstring extension, and refuses to start, as `refuseToStart` says,
		where it does not. Another plugin's polyfill may define the function
		without the constants that the markup passes to it, so it checks for
		one of them too. The loader treats the file as the private runtime's.
	**/
	static function mbstringSource(plan:PluginPlan):String {
		return new WordPressPhpPrinter().print(new PhpFile(PluginPhpTarget.RUNTIME_PATH, null, true, [], [
			PhpIf(PhpNot(PhpFunctionCall("defined", [PhpString("ABSPATH")])), [PhpReturn(PhpBool(false))]),
			PhpIf(PhpBinop("||", PhpNot(PhpFunctionCall("function_exists", [PhpString("mb_convert_case")])),
				PhpNot(PhpFunctionCall("defined", [PhpString("MB_CASE_UPPER_SIMPLE")]))),
				[
					PhpLocal("runtime_requirement", PhpString(mbstringMessage(plan.name, plan.slug)))
				].concat(refuseToStart(plan))),
			PhpReturn(PhpBool(true))
		])).source;
	}

	/**
		The loader of a plugin with a private runtime: it starts the runtime
		(`includes/runtime.php`), then registers the class list of its markup
		and loads the public adapter files, which register the plugin's hooks. It returns false,
		having registered nothing, when the runtime cannot start.
	**/
	static function loaderSource(markup:Null<PluginMarkupCompilation>):String {
		final statements:Array<PhpStmt> = [
			PhpLocal("runtime_status", PhpRequire(PhpBinop(".", PhpMagicConst("__DIR__"), PhpString("/runtime.php")), false)),
			PhpIf(PhpBinop("!==", PhpBool(true), PhpVar("runtime_status")), [PhpReturn(PhpBool(false))])
		].concat(markup == null ? [] : PluginMarkupCompiler.classLoader(PluginMarkupCompiler.classFiles(markup))).concat([
			includePublic("/Bootstrap.php"),
			includePublic("/PrivateBridge.php"),
			includePublic("/register-adapters.php"),
			PhpReturn(PhpBool(true))
		]);
		return new WordPressPhpPrinter().print(new PhpFile("includes/autoload.php", null, true, [], statements)).source;
	}

	/**
		`includes/runtime.php`, which both the loader and `uninstall.php`
		require: it checks that the private runtime can run on this site,
		then defines the polyfills, keeps WordPress's error handling, and
		registers the class map, and returns true. It defines and registers
		nothing, and returns false, when the runtime cannot start, and when a
		visitor requests its URL, or the loader's, without WordPress. It
		registers no hook of the plugin, so `uninstall.php` can call the
		plugin's uninstall callback without loading the rest of the plugin.
	**/
	static function runtimeSource(plan:PluginPlan, runtime:PluginPrivateRuntime):String {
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
			PhpIf(PhpNot(PhpFunctionCall("defined", [PhpString("ABSPATH")])), [PhpReturn(PhpBool(false))])
		].concat(requireRuntimeEnvironment(plan)).concat([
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
				PhpIf(PhpBinop("===", PhpFunctionCall("realpath", [
					PhpBinop(".", PhpFunctionCall("constant", [PhpString("ABSPATH")]), PhpString("wp-includes/compat.php"))
				]), PhpVar("declaring_file")),
					[
						PhpComment("Before PHP 8, WordPress declares str_starts_with() itself, with PHP 8's behavior, before any plugin loads."),
						PhpContinue
					]),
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
			keepWordPressErrorHandling(),
			PhpLocal("autoload_registered", PhpFunctionCall("spl_autoload_register", [
				PhpClosure([PhpParameter.named(id("class_name"), PhpStringType)], [new PhpClosureCapture(id("class_map"))], [
					PhpIf(PhpFunctionCall("isset", [PhpArrayRead(PhpVar("class_map"), PhpVar("class_name"))]),
						[PhpRequireOnce(PhpArrayRead(PhpVar("class_map"), PhpVar("class_name")))])
				], true, PhpVoidType),
				PhpBool(true),
				PhpBool(false)
			])),
			PhpIf(PhpBinop("!==", PhpBool(true), PhpVar("autoload_registered")), [
				PhpExprStmt(PhpFunctionCall("error_log", [
					PhpString("WPHX5202 WordPressHx private runtime could not register its class map.")
				])),
				PhpReturn(PhpBool(false))
			]),
			PhpReturn(PhpBool(true))
		]);
		return new WordPressPhpPrinter().print(new PhpFile(PluginPhpTarget.RUNTIME_PATH, null, true, [], statements)).source;
	}

	/**
		Stops `includes/runtime.php`, before it defines anything, when the
		private runtime cannot run on this site, and says why. The loader and
		`uninstall.php` both start the runtime through that file, so both get
		this check.

		The private runtime is stock Haxe 4.3.7 PHP. Its `String` methods call
		mbstring functions without an encoding argument: `length` is
		`mb_strlen`, `substr` and `charAt` are `mb_substr`, `toUpperCase` is
		`mb_strtoupper`, `String.fromCharCode` is `mb_chr`. So when the first
		private class loads, `Boot::__hx__init` calls
		`mb_internal_encoding('UTF-8')`, for the whole request. The runtime
		starts only where that call is harmless:

		- The mbstring functions exist. WordPress 7.0 requires only the json
		  and hash extensions; without mbstring, the first callback into Haxe
		  stopped with "Call to undefined function mb_internal_encoding()".
		  The check tests the function that `Boot` calls first, as
		  WordPress's `wp_set_internal_encoding()` does.
		- The site's charset is UTF-8. `wp_set_internal_encoding()` sets the
		  internal encoding from the `blog_charset` option just after the
		  plugin files load, and sets UTF-8 when the option is empty or
		  missing. The check applies the same rule, so on such a site
		  `Boot`'s call changes nothing. On another charset it changed the
		  encoding for every later plugin, theme and core function. Setting
		  the old encoding back after `Boot` is not an option: the runtime's
		  strings would then count bytes, and `toUpperCase` and `charAt` would
		  break UTF-8 characters.

		Otherwise the plugin does not start: the runtime file defines no
		polyfill, constant or class map, the loader registers none of the
		plugin's hooks, `uninstall.php` skips the uninstall callback, and no
		Haxe code runs. It stops the plugin's activation with the reason
		through `wp_die()`, and shows the reason in an error notice on every
		admin screen (`all_admin_notices`, which site, network and user admin
		screens all fire) to users who can activate plugins. It logs WPHX5207
		with the reason only where someone can act on it: on admin requests,
		while WordPress activates the plugin (`WP_SANDBOX_SCRAPING`) and under
		WP-CLI. A front-end, REST or cron request logs nothing, so a plugin
		that does not start does not add a line per plugin to the error log on
		every page view. Every plugin built with this check tests the same
		site state, so all of them start or none does; a plugin without a
		private runtime, or one built before this check, does not test it.
	**/
	static function requireRuntimeEnvironment(plan:PluginPlan):Array<PhpStmt> {
		final plugin = plan.name + " (" + plan.slug + ")";
		return [
			PhpIfElse(PhpNot(PhpFunctionCall("function_exists", [PhpString("mb_internal_encoding")])), [
				PhpLocal("runtime_requirement", PhpString(mbstringMessage(plan.name, plan.slug)))
			], [
				// wp_set_internal_encoding() sets UTF-8 for an empty or missing blog_charset too.
				PhpLocal("site_charset", PhpFunctionCall("get_option", [PhpString("blog_charset")])),
				PhpLocal("runtime_requirement",
					PhpTernary(PhpParenthesized(PhpBinop("||", PhpNot(PhpVar("site_charset")), PhpFunctionCall("is_utf8_charset", [PhpVar("site_charset")]))),
						PhpString(""), PhpString(plugin + " cannot run: it needs UTF-8 as the site encoding (the blog_charset option).")))
			]),
			PhpIf(PhpBinop("!==", PhpString(""), PhpVar("runtime_requirement")), [
				PhpComment("Stock Haxe strings need mbstring, and Boot sets mb_internal_encoding('UTF-8') for the whole request.")
			].concat(refuseToStart(plan)))
		];
	}

	/** What a plugin or theme says on a site whose PHP has no mbstring extension. */
	public static function mbstringMessage(name:String, slug:String):String {
		return name + " (" + slug + ") cannot run: it needs the PHP mbstring extension.";
	}

	/**
		Reports the reason in `$runtime_requirement`, as `requireRuntimeEnvironment`
		describes, and leaves `includes/runtime.php` with false.
	**/
	static function refuseToStart(plan:PluginPlan):Array<PhpStmt> {
		final requirement = PhpVar("runtime_requirement");
		final capture = [new PhpClosureCapture(id("runtime_requirement"))];
		final message = PhpFunctionCall("esc_html", [requirement]);
		return [
			PhpIf(PhpBinop("||", PhpBinop("||", PhpFunctionCall("is_admin", []), PhpFunctionCall("defined", [PhpString("WP_SANDBOX_SCRAPING")])),
				PhpParenthesized(PhpBinop("&&", PhpFunctionCall("defined", [PhpString("WP_CLI")]), PhpFunctionCall("constant", [PhpString("WP_CLI")])))),
				[
					PhpComment("Log only where someone can act on it, not on every front-end, REST or cron request."),
					PhpExprStmt(PhpFunctionCall("error_log", [PhpBinop(".", PhpString("WPHX5207 "), requirement)]))
				]),
			PhpExprStmt(PhpFunctionCall("register_activation_hook", [
				PhpBinop(".", PhpFunctionCall("dirname", [PhpMagicConst("__DIR__")]), PhpString("/" + plan.slug + ".php")),
				PhpClosure([], capture, [
					PhpExprStmt(PhpFunctionCall("wp_die", [
						message,
						PhpString(""),
						PhpLongArray([
							{
								key: PhpString("back_link"),
								value: PhpBool(true)
							}
						])
					]))
				], true, PhpVoidType)
			])),
			PhpExprStmt(PhpFunctionCall("add_action", [
				PhpString("all_admin_notices"),
				PhpClosure([], capture, [
					PhpIf(PhpFunctionCall("current_user_can", [PhpString("activate_plugins")]), [
						PhpExprStmt(PhpFunctionCall("wp_admin_notice", [
							message,
							PhpLongArray([
								{
									key: PhpString("type"),
									value: PhpString("error")
								}
							])
						]))
					])
				], true, PhpVoidType)
			])),
			PhpReturn(PhpBool(false))
		];
	}

	/**
		Defines `HAXE_CUSTOM_ERROR_HANDLER` as true before the class map can
		load a private class, unless something defined it already.

		The first private class that an adapter calls loads the stock Haxe
		`php\Boot` class, and `Boot::__hx__init` then sets
		`error_reporting(E_ALL & ~E_DEPRECATED)` and installs an error handler
		that throws `ErrorException` for every reported warning and notice. It
		undoes both only when another handler was installed first, and
		WordPress core installs none. Without this constant, a WordPressHx
		plugin turns notices back on when `WP_DEBUG` is off, and turns every
		warning or notice of the rest of the request, from any plugin, theme or
		core and from `_doing_it_wrong()`, into an uncaught exception, which is
		a fatal error. The constant is Haxe 4.3.7's switch for a host that owns
		error handling, as WordPress does (`wp_debug_mode`).

		A PHP constant is process-wide. Every WordPressHx plugin defines the
		same value, so the first one to load decides for all of them. A stock
		Haxe PHP runtime of another kind that boots later in the request also
		leaves error handling to WordPress, as it already does whenever another
		plugin installed a handler first. A value the site defined itself, for
		example in `wp-config.php`, is kept.
	**/
	static function keepWordPressErrorHandling():PhpStmt {
		return PhpIf(PhpNot(PhpFunctionCall("defined", [PhpString(HAXE_ERROR_HANDLER_CONSTANT)])), [
			PhpComment("Leave error_reporting and the error handler to WordPress: stock Haxe would turn every warning and notice into an exception."),
			PhpExprStmt(PhpFunctionCall("define", [PhpString(HAXE_ERROR_HANDLER_CONSTANT), PhpBool(true)]))
		]);
	}

	static function requiredPolyfillPath(runtime:PluginPrivateRuntime):String {
		for (file in runtime.files) {
			if (file.lane == PrivateRuntime && StringTools.endsWith(file.relativePath, "/_polyfills.php")) {
				return file.relativePath.substr("private/wordpresshx/runtime/".length);
			}
		}
		throw new wordpresshx.cli.CliFailure("WPHX5200", "private PHP package lost its admitted polyfill path", 5, "private-php-emission");
	}

	static function includePublic(path:String):PhpStmt {
		return PhpRequireOnce(PhpBinop(".", PhpMagicConst("__DIR__"), PhpString(path)));
	}

	static function pluginSource(plan:PluginPlan):PhpSourceRange {
		return PluginPhpTarget.source(plan.location);
	}

	static function hookKind(kind:PluginHookKind):WordPressHookKind {
		return switch kind {
			case Action: WordPressHookKind.Action;
			case Filter: WordPressHookKind.Filter;
		};
	}

	static function id(value:String):PhpIdentifier {
		return PhpIdentifier.named(value);
	}
}
