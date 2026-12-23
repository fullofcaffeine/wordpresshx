package wordpresshx.cli.project;

import haxe.Exception;
import js.lib.Error;
import js.node.Buffer;
import js.node.ChildProcess;
import js.node.ChildProcess.ChildProcessSpawnSyncResult;
import js.node.Fs;
import js.node.Os;
import js.node.Path;
import reflaxe.php.compiler.PhpArtifactLayout;
import reflaxe.php.ir.PhpArrayEntry;
import reflaxe.php.ir.PhpExpr;
import reflaxe.php.ir.PhpIdentifier;
import reflaxe.php.ir.PhpParameter;
import reflaxe.php.ir.PhpStmt;
import reflaxe.php.ir.PhpType;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.closedjson.JsonParser;
import wordpresshx.cli.closedjson.JsonReader;
import wordpresshx.cli.closedjson.JsonValue;
import wordpresshx.plan.PhpTargetRules;
import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.PluginPlanCodec;
import wordpresshx.plan.PluginPlanRules.RestRules;
import wordpresshx.plan.ThemePlan;
import wordpresshx.plan.ThemePlanCodec;
import wordpresshx.cli.SourcePosition.SourceOrigin;

using wordpresshx.cli.project.PluginPlanTools;

/** The markup package after reflaxe.php compiled it: its PHP classes, one in each file. */
typedef PluginMarkupCompilation = {
	/** `<entry package>.markup`. */
	final packageName:String;

	/** `<plugin namespace>\Markup`, the PHP namespace of every generated class. */
	final namespace:String;

	final files:Array<PluginEmittedFile>;
}

/** A class below `includes/`: its PHP name, without a leading backslash, and its file from the plugin or theme folder. */
typedef PhpClassFile = {
	final className:String;
	final path:String;
}

/**
	The markup package, `<entry package>.markup`, compiled through reflaxe.php
	with server HXX into the plugin's public PHP (ADR-005, ADR-011).

	Every module in the package is compiled, together with the project code
	it calls. reflaxe.php reports code it does not admit as a positioned
	error; nothing falls back to stock Haxe. Its classes are declared in the
	plugin's own PHP namespace, so two plugins cannot collide, and hook
	callbacks of the package return `ServerMarkup` through the generated
	adapter, as does the render function of a dynamic block; a settings page
	prints its intro's `ServerMarkup`. The stock Haxe compiles type only the
	package's signatures (`WordPress.markupLane`).
**/
/** A markup function the compiled package must declare, and what calls it, for the report when it does not. */
private typedef RequiredMethod = {
	final className:String;
	final methodName:String;
	final what:String;
}

class PluginMarkupCompiler {
	/** The start of its temporary directories' names (PrivateTemporaryDirectory). */
	public static inline final TEMPORARY_PREFIX = "wordpresshx-markup-";

	static inline final OUTPUT_DIRECTORY = "includes/markup/";
	static inline final REFLAXE = "reflaxe:4.0.0-beta";
	static inline final PROFILE = "php74-modern-v1";
	static final CLASS_DECLARATION = ~/\nclass ([A-Za-z_][A-Za-z0-9_]*) \{\n/;

	/** A call in reflaxe.php's output. In a string of the PHP, the backslash before the name would be two. */
	static final CASE_CALL = ~/[^\\]\\mb_convert_case\(/;

	static final MODULE_SEGMENT = ~/^[A-Za-z_][A-Za-z0-9_]*$/;

	/** Packages owned by the SDK, reflaxe.php, tink_hxx and its closure, and the Haxe 4.3.7 standard library. */
	static final RESERVED_PACKAGES = [
		"wordpress/hx",
		"reflaxe",
		"tink",
		"haxe",
		"sys",
		"eval",
		"php",
		"cpp",
		"cs",
		"flash",
		"hl",
		"java",
		"js",
		"jvm",
		"lua",
		"neko",
		"python"
	];

	/**
		The top-level modules of the Haxe 4.3.7 standard library, in lower case:
		a case-insensitive file system resolves any spelling of the file name.
	**/
	static final STANDARD_TOP_LEVEL_MODULES = [
		"any",
		"array",
		"class",
		"date",
		"datetools",
		"ereg",
		"enum",
		"enumvalue",
		"intiterator",
		"lambda",
		"list",
		"map",
		"math",
		"reflect",
		"std",
		"stdtypes",
		"string",
		"stringbuf",
		"stringtools",
		"sys",
		"type",
		"uint",
		"unicodestring",
		"xml"
	];

	static final GRAPH_PATH = ~/^(?:modules\/(?:[0-9]+_[A-Za-z_][A-Za-z0-9_]*\/)+[0-9]+_[A-Za-z_][A-Za-z0-9_]*|runtime\/ReflaxePhp[A-Za-z0-9]+Runtime)\.php$/;

	/** `<entry package>.markup`, where the entry package holds the configured entry point. */
	public static function packageName(context:ProjectContext):String {
		final parts = ProjectContract.string(context.bootstrap.config, "entryPoint", "project configuration").split(".");
		parts.pop();
		return parts.concat(["markup"]).join(".");
	}

	/**
		The project source root whose markup package directory holds a Haxe
		module, or null when the project has none. A directory without a
		module is no package yet, whatever else it holds: `wphx new plugin`
		writes `markup/import.hx` before the plugin has markup, and a file
		such as `.DS_Store` or a README is not code.
	**/
	public static function sourceRoot(context:ProjectContext):Null<String> {
		final pack = packageName(context);
		final relative = pack.split(".").join("/");
		final roots:Array<String> = [];
		for (root in context.bootstrap.sourceRoots) {
			final directory = Path.resolve(context.bootstrap.root, root, relative);
			final found:Array<String> = [];
			if (Fs.existsSync(directory) && Fs.lstatSync(directory).isDirectory()) {
				collectModules(directory, pack, found);
			}
			if (found.length > 0) {
				roots.push(root);
			}
		}
		if (roots.length > 1) {
			throw new CliFailure("WPHX3600", "the markup package " + packageName(context) + " is in more than one source root: " + roots.join(", "), 6,
				"haxe-typing-and-plan", null, ["Keep the markup package in one source root."]);
		}
		return roots.length == 0 ? null : roots[0];
	}

	/** The PHP class, without a leading backslash, of a markup-package Haxe class. */
	public static function phpClass(compilation:PluginMarkupCompilation, className:String):String {
		return compilation.namespace + "\\" + PhpArtifactLayout.className(className.split("."));
	}

	/**
		Whether the markup's PHP calls `mb_convert_case`, which `toUpperCase`
		and `toLowerCase` become. PHP has that function only with its mbstring
		extension; WordPress supplies the other mbstring functions that this
		PHP calls.
	**/
	public static function needsMbstring(compilation:PluginMarkupCompilation):Bool {
		return Lambda.exists(compilation.files, file -> CASE_CALL.match(file.bytes.toString("utf8")));
	}

	/** The PHP class of each file of the compiled package, for `classLoader`. */
	public static function classFiles(compilation:PluginMarkupCompilation):Array<PhpClassFile> {
		return [
			for (file in compilation.files) {
				// The first declaration is the class: only comments can come before it, and
				// their lines start with a space or an asterisk.
				if (!CLASS_DECLARATION.match(file.bytes.toString("utf8"))) {
					throw invalid("reflaxe.php wrote a file without a class: " + file.relativePath);
				}
				{className: compilation.namespace + "\\" + CLASS_DECLARATION.matched(1), path: file.relativePath};
			}
		];
	}

	/**
		The statement of a plugin's or theme's `includes/autoload.php` that
		loads each listed class when a request first uses it, so a page that
		shows none of the markup reads none of its files. The list is closed:
		a class outside it is left to the site's other loaders, and no path is
		built from a class name. It is inside the function because WordPress
		loads plugins and themes in the global scope.
	**/
	public static function classLoader(files:Array<PhpClassFile>):Array<PhpStmt> {
		if (files.length == 0) {
			return [];
		}
		final entries:Array<PhpArrayEntry> = [
			for (file in files)
				{
					key: PhpString(file.className),
					value: PhpBinop(".", PhpMagicConst("__DIR__"), PhpString("/" + file.path.substr("includes/".length)))
				}
		];
		final file = PhpArrayRead(PhpVar("class_files"), PhpVar("class_name"));
		return [
			PhpExprStmt(PhpFunctionCall("spl_autoload_register", [
				PhpClosure([PhpParameter.named(PhpIdentifier.named("class_name"), PhpStringType)], [], [
					PhpLocal("class_files", PhpLongArray(entries)),
					PhpIf(PhpFunctionCall("isset", [file]), [PhpRequireOnce(file)])
				], true, PhpVoidType)
			]))
		];
	}

	/**
		The arguments a stock Haxe compile of this project needs for the
		markup package: `ServerMarkup` on the class path and signature-only
		typing (`WordPress.markupLane`). Empty when the project has none.
	**/
	public static function stockArguments(context:ProjectContext):Array<String> {
		if (sourceRoot(context) == null) {
			return [];
		}
		// Checked before the first compile: a module that replaces a standard-library
		// module would otherwise break the stock typing compile with a confusing error.
		requireNoReservedModules(context);
		return [
			"-cp",
			Path.join(requireSdk(context), "packages/hxx/src"),
			"-D",
			"wordpress-hx-markup-package=" + packageName(context),
			"--macro",
			"wordpresshx.WordPress.markupLane()"
		];
	}

	/**
		The reflaxe.php compile's arguments before the plan's checks and the
		package's modules. `tinkHxx` puts the HXX parser's libraries on the
		class path. Haxe searches the last class path first: the project's
		source root comes first, so no project module can replace an SDK,
		compiler, or parser module.
	**/
	static function laneArguments(context:ProjectContext, sourceRoot:String, tinkHxx:Array<String>, sdk:String, reflaxe:String, apiRoot:String,
			graphRoot:String, namespace:String):Array<String> {
		return ["-cp", sourceRoot].concat(tinkHxx).concat([
			"-cp",
			Path.join(sdk, "packages/hxx/src"),
			"-cp",
			Path.join(sdk, "compiler/reflaxe.php/src"),
			"-cp",
			Path.join(reflaxe, "src"),
			"-cp",
			apiRoot,
			"-D",
			"reflaxe=4.0.0-beta",
			"--macro",
			"nullSafety(\"reflaxe\")",
			"--macro",
			"reflaxe.ReflectCompiler.Start()",
			"-D",
			"reflaxe_php_profile=" + PROFILE,
			"-D",
			"reflaxe_php_source_root=" + sourceRoot,
			"-D",
			"reflaxe_php_output=" + graphRoot,
			"-D",
			"reflaxe_php_library",
			"-D",
			"reflaxe_php_namespace=" + namespace,
			// The text domain of wordpresshx.I18n.tr and trn in the markup package; the plan's slug, which
			// PluginPlanReader requires to be the configured project ID.
			"-D",
			"wordpress-hx-project-id=" + PluginPlanReader.configuredProjectId(context),
			// The package whose classes may write a typed admin link (AdminUrlMacros): this compile also types the
			// project code that markup calls, which the stock compiles see only through markup's signatures.
			"-D",
			"wordpress-hx-markup-lane=" + packageName(context),
			"--macro",
			"wordpress.hx.hxx.ServerHxx.enable()",
			"--macro",
			"wordpresshx._internal.AdminPageMacros.formsInMarkup()",
			"--macro",
			"wordpresshx.WordPress.checkMarkupCallbacks()"
		]);
	}

	/** The reflaxe.php compile's arguments after the package's modules. */
	static function closingArguments(packageName:String):Array<String> {
		return [
			"--macro",
			"reflaxe.php.compiler.CompilerInit.Start()",
			// After CompilerInit: Haxe runs the after-typing callback registered last first,
			// so the refusal of wordpresshx.api comes before reflaxe.php lowers that code.
			"--macro",
			"wordpresshx.WordPress.rejectApiInMarkup(\"" + packageName + "\")"
		];
	}

	/** The reflaxe directory that `ideArguments` found for each Haxe shim, so that `wphx dev` asks haxelib once. */
	static final ideReflaxeRoots:Map<String, String> = [];

	/**
		The markup compile as the project's editor configuration
		(IdeConfiguration) gives it to a Haxe language server, which runs Haxe
		in the project root, or null when the project has no markup package.
		It has no plan, so it checks no hook callback, render function or
		intro against one, and it types the package with `include`, which
		finds a module added after wphx wrote the configuration. The PHP
		namespace, which only names the generated classes, is a plugin's default
		one, also for a theme.
		The parser's libraries are resolved here, so the language server
		needs no Lix scope of the SDK. `apiRoot` and `graphRoot`, where
		reflaxe.php writes when a compile is not a display request, are
		relative to the project root.
	**/
	public static function ideArguments(context:ProjectContext, apiRoot:String, graphRoot:String):Null<Array<String>> {
		final root = sourceRoot(context);
		if (root == null) {
			return null;
		}
		final sdk = requireSdk(context);
		final haxe = PluginEditorBuild.lixHaxeShim();
		if (haxe == null) {
			throw missingSdk("no Lix Haxe shim is on PATH");
		}
		final pack = packageName(context);
		final namespace = PhpTargetRules.defaultNamespace(PluginPlanReader.configuredProjectId(context)) + "\\Markup";
		final tinkHxx = IdeConfiguration.resolveLibraries(haxe, Path.join(sdk, "packages/hxx"), ["-lib", "tink_hxx"]);
		final known = ideReflaxeRoots.get(haxe);
		final reflaxe = known == null ? reflaxeRoot(haxe) : known;
		ideReflaxeRoots.set(haxe, reflaxe);
		return laneArguments(context, root, tinkHxx, sdk, reflaxe, apiRoot, graphRoot,
			namespace).concat(["--macro", "include('" + pack + "', true)"]).concat(closingArguments(pack)).concat(["--no-output"]);
	}

	/**
		Compile the markup package, or return null when the project has none.
		The render function of each dynamic block of the plan is in the
		package, and this compile checks it.
	**/
	public static function compile(context:ProjectContext, plan:PluginPlan):Null<PluginMarkupCompilation> {
		final root = sourceRoot(context);
		final renders = plan.dynamicBlocks();
		if (root == null) {
			if (plan.markupCallbacks().length > 0 || plan.introPages().length > 0 || plan.markupNotices().length > 0 || plan.adminPages.length > 0
				|| renders.length > 0) {
				throw invalid("the plugin plan or a dynamic block names markup functions, but the project has no markup package");
			}
			return null;
		}
		final introPages = plan.introPages();
		final notices = plan.markupNotices();
		final required:Array<RequiredMethod> = [];
		for (callback in plan.markupCallbacks()) {
			required.push({className: callback.className, methodName: callback.methodName, what: "the markup callback " + callback.identity()});
		}
		for (entry in renders) {
			required.push({className: entry.render.className, methodName: entry.render.methodName, what: "the render function of " + entry.block.name});
		}
		for (page in introPages) {
			final intro = page.intro;
			if (intro != null) {
				required.push({className: intro.className, methodName: intro.methodName, what: "the intro of the settings page " + page.slug});
			}
		}
		for (notice in notices) {
			required.push({
				className: notice.message.className,
				methodName: notice.message.methodName,
				what: "the message function of the admin notice " + notice.message.identity()
			});
		}
		for (page in plan.adminPages) {
			required.push({className: page.body.className, methodName: page.body.methodName, what: "the body of the admin page " + page.slug});
		}
		return compileLane(context, root, plan.php.namespace + "\\Markup", temporaryRoot -> {
			final arguments:Array<String> = [];
			final callbacks = plan.markupCallbacks();
			if (callbacks.length > 0) {
				arguments.push("-D");
				arguments.push("wordpress-hx-markup-callbacks=" + [for (callback in callbacks) callbackEntry(callback)].join(";"));
			}
			if (renders.length > 0) {
				arguments.push("-D");
				arguments.push("wordpress-hx-block-renders=" + [for (entry in renders) renderEntry(entry.block, entry.render)].join(";"));
			}
			if (introPages.length > 0) {
				arguments.push("-D");
				arguments.push("wordpress-hx-settings-intros=" + [for (page in introPages) introEntry(page)].join(";"));
			}
			if (notices.length > 0) {
				arguments.push("-D");
				arguments.push("wordpress-hx-notice-messages=" + [for (notice in notices) callbackEntry(notice.message)].join(";"));
			}
			if (plan.adminPages.length > 0) {
				arguments.push("-D");
				arguments.push("wordpress-hx-admin-bodies=" + [for (page in plan.adminPages) page.slug + "=" + callbackEntry(page.body)].join(";"));
			}
			// The action of each form class, for AdminPage.action; always given, as the page slugs below.
			arguments.push("-D");
			arguments.push("wordpress-hx-admin-actions=" + [for (action in plan.adminActions()) action.form + "=" + action.name].join(";"));
			// SettingsPage.url, PostTypes.listUrl and PostTypes.newUrl link to the page slugs and post type
			// names that the registration uses (AdminUrlMacros). Always given, also empty: only the editor's
			// compile of the package, which has no plan, goes without them.
			arguments.push("-D");
			arguments.push("wordpress-hx-settings-pages=" + [for (page in plan.settingsPages) page.className + "=" + page.slug].join(";"));
			arguments.push("-D");
			arguments.push("wordpress-hx-post-types=" + [for (postType in plan.postTypes) postType.className + "=" + postType.name].join(";"));
			final loaded = loadedEntries(plan);
			if (loaded.length > 0) {
				arguments.push("-D");
				arguments.push("wordpress-hx-markup-loaded=" + loaded.join(";"));
			}
			// Each block's context record, which this compile derives again from the context class.
			final contexts = [
				for (entry in renders) {
					final blockContext = entry.block.context;
					if (blockContext != null) entry.block.name + " " + blockContext.className + " " + PluginPlanCodec.contextText(blockContext);
				}
			];
			if (contexts.length > 0) {
				final contextsPath = Path.join(temporaryRoot, "planned-contexts.txt");
				Fs.writeFileSync(contextsPath, contexts.join("\n") + "\n");
				arguments.push("-D");
				arguments.push("wordpress-hx-planned-contexts=" + contextsPath);
			}
			arguments;
		}, required);
	}

	/**
		Compile a theme's markup package, which holds every template, header
		and footer function the theme plan names; this compile checks each of
		them against the plan (`ThemeDeclaration.checkTemplates`).
	**/
	public static function compileTheme(context:ProjectContext, plan:ThemePlan):PluginMarkupCompilation {
		final renders:Array<{place:String, render:ThemeRender}> = [
			for (template in plan.templates)
				{place: (template.slot : String), render: template.render}
		];
		final header = plan.header;
		if (header != null) {
			renders.push({place: "header", render: header});
		}
		final footer = plan.footer;
		if (footer != null) {
			renders.push({place: "footer", render: footer});
		}
		final root = sourceRoot(context);
		if (root == null) {
			if (renders.length == 0) {
				// Every template is hand-written (Templates.external), and the shell has no markup of its own.
				return {packageName: packageName(context), namespace: plan.php.namespace + "\\Markup", files: []};
			}
			throw invalid("the theme plan names markup functions, but the project has no markup package");
		}
		final required:Array<RequiredMethod> = [
			for (entry in renders)
				{className: entry.render.className, methodName: entry.render.methodName, what: "the " + entry.place + " function of the theme"}
		];
		return compileLane(context, root, plan.php.namespace + "\\Markup", temporaryRoot -> {
			final path = Path.join(temporaryRoot, "theme-renders.txt");
			Fs.writeFileSync(path, [
				for (entry in renders)
					entry.place
					+ " "
					+ entry.render.className
					+ " "
					+ entry.render.methodName
					+ " "
					+ ThemePlanCodec.localsText(entry.render.locals)
					+ " "
					+ ThemePlanCodec.requestText(entry.render.request)
					+ "\n"].join(""));
			[
				"-D",
				"wordpress-hx-theme-renders=" + path,
				"-D",
				"wordpress-hx-theme-supports=" + [for (support in plan.supports) (support : String)].join(","),
				"-D",
				"wordpress-hx-theme-menus=" + [for (menu in plan.menus) menu.location].join(","),
				// A theme declares no settings pages and no post types, so an admin link in its markup names a
				// class that is not listed: WPHX7327 or WPHX7993 (AdminUrlMacros), not a defect of wphx.
				"-D",
				"wordpress-hx-settings-pages=",
				"-D",
				"wordpress-hx-post-types=",
				"-D",
				"wordpress-hx-admin-actions=",
				"--macro",
				"wordpresshx._internal.ThemeDeclaration.checkTemplates()"
			];
		}, required);
	}

	/**
		The reflaxe.php compile of the markup package below `root`, into the
		PHP namespace `namespace`: `checks` gives the arguments that make the
		compile check the plan's functions (it may write files below the
		compile's private directory, which it receives), and each of
		`required` must then be a method of a compiled class.
	**/
	static function compileLane(context:ProjectContext, root:String, namespace:String, checks:String->Array<String>,
			required:Array<RequiredMethod>):PluginMarkupCompilation {
		final packageName = packageName(context);
		final markupDirectory = root + "/" + packageName.split(".").join("/");
		// sourceRoot found at least one module there.
		final modules = modules(context, markupDirectory, packageName);
		requireNoReservedModules(context);
		final sdk = requireSdk(context);
		final haxe = PluginEditorBuild.lixHaxeShim();
		if (haxe == null) {
			throw missingSdk("no Lix Haxe shim is on PATH");
		}
		final reflaxe = reflaxeRoot(haxe);
		final sourceRoot = Path.join(context.bootstrap.root, root);
		final temporaryRoot = PrivateTemporaryDirectory.create(TEMPORARY_PREFIX, Fs.realpathSync(Os.tmpdir()));
		try {
			final graphRoot = Path.join(temporaryRoot, "graph");
			final apiRoot = Path.join(temporaryRoot, "api");
			Fs.mkdirSync(apiRoot, 0x1c0);
			PluginMacroRuntime.writeProjectApi(apiRoot);
			final arguments = laneArguments(context, sourceRoot, ["-lib", "tink_hxx"], sdk, reflaxe, apiRoot, graphRoot, namespace);
			for (argument in checks(temporaryRoot)) {
				arguments.push(argument);
			}
			for (module in modules) {
				arguments.push(module);
			}
			for (argument in closingArguments(packageName)) {
				arguments.push(argument);
			}
			final result:ChildProcessSpawnSyncResult = ChildProcess.spawnSync(haxe, arguments, {
				cwd: Path.join(sdk, "packages/hxx"),
				encoding: "utf8",
				timeout: 300000,
				stdio: ["ignore", "pipe", "pipe"]
			});
			if (result.error != null) {
				throw new CliFailure("WPHX2001", "the Lix Haxe shim for the markup package did not start or did not finish within 5 minutes", 6,
					"haxe-typing-and-plan", markupDirectory, [
						"Install the exact Lix package and run lix download in the SDK's packages/hxx directory."
					]);
			}
			CompileInterrupted.check(result, "the markup compile", "haxe-typing-and-plan");
			if (result.status != 0) {
				final errors = [
					for (line in (Std.string(result.stderr) + "\n" + Std.string(result.stdout)).split("\n"))
						if (StringTools.trim(line).length > 0 && line.indexOf(" : Warning : ") < 0) line
				];
				final paths = CompilerOutput.paths(context, [
					CompilerOutput.root(temporaryRoot, "<markup-build>", SourceOrigin.Generated),
					CompilerOutput.root(sdk, "<browser-sdk>", SourceOrigin.External),
					CompilerOutput.root(reflaxe, "<reflaxe>", SourceOrigin.External)
				]);
				final transcript = CompilerOutput.transcript(context, errors.join("\n"));
				final positioned = CompilerOutput.errors(paths, Std.string(result.stderr), Path.join(sdk, "packages/hxx"));
				throw new CliFailure("WPHX2002", transcript.length == 0 ? "markup package typing failed" : transcript, 6, "haxe-typing-and-plan",
					markupDirectory, [
						"Fix the reported Haxe source error; code in the markup package must be code reflaxe.php compiles."
					], null, positioned, paths);
			}
			final compilation:PluginMarkupCompilation = {packageName: packageName, namespace: namespace, files: readGraph(context, graphRoot, namespace)};
			for (method in required) {
				requireMethod(compilation, method.className, method.methodName, method.what);
			}
			removeTree(temporaryRoot);
			return compilation;
		} catch (failure:Exception) {
			removeTree(temporaryRoot);
			throw failure;
		} catch (failure:Error) {
			removeTree(temporaryRoot);
			throw failure;
		}
	}

	/** `<class>.<method>(<name>:<type>,...)`, the plan's view of a markup callback that WordPress.checkMarkupCallbacks verifies. */
	static function callbackEntry(callback:PluginHookCallback):String {
		return callback.className + "." + callback.methodName + "(" + [
			for (parameter in callback.parameters)
				parameter.name + ":" + haxeTypeName(parameter.type)
		].concat(settingsEntries(callback.settings)).join(",") + ")";
	}

	/** Settings objects as `<name>:<settings class>`, after the WordPress values. */
	static function settingsEntries(settings:Array<PluginSettingsParameter>):Array<String> {
		return [for (setting in settings) setting.name + ":" + setting.className];
	}

	/**
		`<block>=<class>.<method>(<record>:<attributes class>,<name>:<settings class>,...)`,
		a dynamic block's render function as WordPress.checkMarkupCallbacks
		verifies it: the attributes record, then the context record
		(`<name>:<context class>`) and the inner content
		(`<name>:wordpress.hx.hxx.BlockContent`) when it takes them, then the
		settings classes. The loader's result, which comes before the settings,
		is in `loadedEntries`.
	**/
	static function renderEntry(block:PluginBlock, render:PluginRenderCall):String {
		final context = block.context;
		final parameters = [render.attributesName + ":" + block.attributes];
		if (render.contextName != null && context != null) {
			parameters.push(render.contextName + ":" + context.className);
		}
		if (render.contentName != null) {
			parameters.push(render.contentName + ":" + BLOCK_CONTENT_TYPE);
		}
		return block.name
			+ "="
			+ render.className
			+ "."
			+ render.methodName
			+ "("
			+ parameters.concat(settingsEntries(render.settings)).join(",")
			+ ")";
	}

	/** The type of a block's inner content in a render function. */
	static inline final BLOCK_CONTENT_TYPE = "wordpress.hx.hxx.BlockContent";

	/** The index of a render function's parameter that takes its loader's result: after the attributes record, the context record and the inner content. */
	public static function loadedIndex(render:PluginRenderCall):Int {
		return 1 + (render.contextName == null ? 0 : 1) + (render.contentName == null ? 0 : 1);
	}

	/**
		`<page slug>=<class>.<method>(<name>:<settings class>)`, a settings page
		intro as WordPress.checkMarkupCallbacks verifies it: the page's settings
		class.
	**/
	static function introEntry(page:PluginSettingsPage):String {
		final intro = page.intro;
		if (intro == null) {
			throw invalid("settings page " + page.slug + " has no intro");
		}
		return page.slug + "=" + callbackEntry(intro);
	}

	/**
		`block:<block name>=<parameter>:<result>`,
		`intro:<page slug>=<parameter>:<result>` and
		`page:<page slug>=0:<parameter>:<result>`: the parameter of a render
		function, intro or admin page body that takes its loader's result, and that result as
		`RestRules.responseSignature` writes it, which
		WordPress.checkMarkupCallbacks verifies against the function.
	**/
	static function loadedEntries(plan:PluginPlan):Array<String> {
		final entries:Array<String> = [];
		for (entry in plan.dynamicBlocks()) {
			final loader = entry.render.loader;
			if (loader != null) {
				// The second parameter is written without its index, as before a render function could take a context or inner content.
				final index = loadedIndex(entry.render);
				entries.push("block:" + entry.block.name + "=" + (index == 1 ? "" : index + ":") + loader.parameter + ":"
					+ RestRules.responseSignature(loader.result, false));
			}
		}
		for (page in plan.introPages()) {
			final loader = page.introLoader;
			if (loader != null) {
				entries.push("intro:" + page.slug + "=" + loader.parameter + ":" + RestRules.responseSignature(loader.result, false));
			}
		}
		for (page in plan.adminPages) {
			final loader = page.loader;
			if (loader != null) {
				entries.push("page:" + page.slug + "=0:" + loader.parameter + ":" + RestRules.responseSignature(loader.result, false));
			}
		}
		return entries;
	}

	static function haxeTypeName(type:PluginHookValue):String {
		return switch type {
			case HookString: "String";
			case HookInt: "Int";
			case HookBool: "Bool";
			case HookVoid | HookMarkup: throw invalid("a markup callback parameter cannot be Void or ServerMarkup");
		};
	}

	/**
		Project modules may not live in packages that the SDK, reflaxe.php, the
		HXX parser, or the Haxe 4.3.7 standard library own, nor use a top-level
		standard-library module name. Haxe prefers a project class path to the
		standard library, so in the markup compile such a module could replace
		code that escapes markup or that the lowering macros run.
	**/
	static function requireNoReservedModules(context:ProjectContext):Void {
		for (root in context.bootstrap.sourceRoots) {
			for (reserved in RESERVED_PACKAGES) {
				final directory = Path.resolve(context.bootstrap.root, root, reserved);
				if (!Fs.existsSync(directory) || !Fs.lstatSync(directory).isDirectory()) {
					continue;
				}
				final found:Array<String> = [];
				collectModules(directory, reserved.split("/").join("."), found);
				if (found.length > 0) {
					found.sort(compareText);
					throw reservedModule(root, found[0]);
				}
			}
			final directory = Path.resolve(context.bootstrap.root, root);
			final names = Fs.existsSync(directory) ? Fs.readdirSync(directory) : [];
			names.sort(compareText);
			for (name in names) {
				final module = StringTools.endsWith(name, ".hx") ? name.substr(0, name.length - 3) : "";
				if (STANDARD_TOP_LEVEL_MODULES.indexOf(module.toLowerCase()) >= 0 && Fs.lstatSync(Path.join(directory, name)).isFile()) {
					throw reservedModule(root, module);
				}
			}
		}
	}

	static function reservedModule(root:String, module:String):CliFailure {
		return new CliFailure("WPHX3602",
			"project module "
			+ module
			+ " is in a package or has a name that the WordPressHx SDK, reflaxe.php, tink_hxx, or the Haxe standard library owns",
			6, "haxe-typing-and-plan", root
			+ "/"
			+ module.split(".").join("/")
			+ ".hx", [
				"Move the module into the plugin's own package; the markup package compiles with the SDK's own escaping code and the standard library."
			]);
	}

	/** Every module below the markup package directory, by its dotted Haxe path, sorted. */
	static function modules(context:ProjectContext, markupDirectory:String, packageName:String):Array<String> {
		final result:Array<String> = [];
		collectModules(Path.resolve(context.bootstrap.root, markupDirectory), packageName, result);
		result.sort(compareText);
		return result;
	}

	static function collectModules(directory:String, prefix:String, result:Array<String>):Void {
		final names = Fs.readdirSync(directory);
		names.sort(compareText);
		for (name in names) {
			final path = Path.join(directory, name);
			final stats = Fs.lstatSync(path);
			if (stats.isDirectory() && MODULE_SEGMENT.match(name)) {
				collectModules(path, prefix + "." + name, result);
			} else if (stats.isFile()
				&& StringTools.endsWith(name, ".hx")
				&& name != "import.hx"
				&& MODULE_SEGMENT.match(name.substr(0, name.length - 3))) {
				// `import.hx` is not a module: Haxe adds its imports to every module of its directory and below.
				result.push(prefix + "." + name.substr(0, name.length - 3));
			}
		}
	}

	/** The class files of reflaxe.php's artifact graph, in its load order, at their plugin paths. */
	static function readGraph(context:ProjectContext, graphRoot:String, namespace:String):Array<PluginEmittedFile> {
		final loadOrder = try {
			final manifest = JsonReader.from(JsonParser.parse(Fs.readFileSync(Path.join(graphRoot, "reflaxe.php-artifacts.json")).toString("utf8")),
				"reflaxe.php artifact graph", "WPHX3601");
			if (manifest.string("format", "WPHX3601") != "reflaxe.php-artifact-graph.v1"
				|| !manifest.value("entrypoint", "WPHX3601").match(NullValue)
				|| manifest.string("namespace", "WPHX3601") != namespace) {
				throw invalid("reflaxe.php did not write a library graph in the plugin's markup namespace");
			}
			manifest.strings("loadOrder", "WPHX3601");
		} catch (failure:CliFailure) {
			throw failure;
		} catch (failure:Exception) {
			throw invalid("the reflaxe.php artifact graph is invalid: " + failure.message);
		}
		final files:Array<PluginEmittedFile> = [];
		for (path in loadOrder) {
			if (!GRAPH_PATH.match(path)) {
				throw invalid("reflaxe.php wrote an unexpected class path: " + path);
			}
			final bytes = Fs.readFileSync(Path.join(graphRoot, path));
			final source = bytes.toString("utf8");
			if (Buffer.compareBuffers(bytes, Buffer.from(source, "utf8")) != 0
				|| !StringTools.startsWith(source, "<?php\n")
				|| source.indexOf("\nnamespace " + namespace + ";\n") < 0) {
				throw invalid("reflaxe.php wrote a class outside the plugin's markup namespace: " + path);
			}
			// reflaxe.php emits only classes under the source root, so no parser or UI runtime can
			// be among them; the class text is the author's markup and is not scanned for words.
			if (source.indexOf(context.bootstrap.root) >= 0) {
				throw invalid("a local path reached the generated PHP: " + path);
			}
			files.push(new PluginEmittedFile(PublicMarkup, "markup-class", OUTPUT_DIRECTORY + path, source));
		}
		return files;
	}

	/** An adapter calls a markup function directly, so its class and method must be in the graph. */
	static function requireMethod(compilation:PluginMarkupCompilation, className:String, methodName:String, subject:String):Void {
		final segments = className.split(".");
		final path = OUTPUT_DIRECTORY + PhpArtifactLayout.typePath(className, segments[segments.length - 1]);
		for (file in compilation.files) {
			if (file.relativePath == path) {
				final source = file.bytes.toString("utf8");
				if (source.indexOf("\nclass " + PhpArtifactLayout.className(segments) + " {\n") >= 0
					&& source.indexOf("\tpublic static function " + methodName + "(") >= 0) {
					return;
				}
			}
		}
		throw invalid("reflaxe.php output has no class method for " + subject);
	}

	static function requireSdk(context:ProjectContext):String {
		final sdk = PluginEditorBuild.exposedSdk();
		if (sdk == null) {
			throw missingSdk("no browser-sdk directory is installed next to the CLI");
		}
		for (required in [
			"packages/hxx/src",
			"packages/hxx/haxe_libraries/tink_hxx.hxml",
			"compiler/reflaxe.php/src"
		]) {
			if (!Fs.existsSync(Path.join(sdk, required))) {
				throw missingSdk("the SDK is missing " + required);
			}
		}
		return sdk;
	}

	/** reflaxe 4.0.0-beta from Haxelib, as the server HXX gates use it. */
	static function reflaxeRoot(haxe:String):String {
		// The haxelib of the same Lix toolchain as the Haxe shim: a machine can have
		// another haxelib first on PATH, with a different library repository.
		final haxelib = Path.join(Path.dirname(haxe), "haxelib");
		final result:ChildProcessSpawnSyncResult = ChildProcess.spawnSync(Fs.existsSync(haxelib) ? haxelib : "haxelib", ["libpath", REFLAXE], {
			encoding: "utf8",
			timeout: 30000,
			stdio: ["ignore", "pipe", "pipe"]
		});
		final root = result.error == null && result.status == 0 ? StringTools.trim(Std.string(result.stdout)) : "";
		final manifest = Path.join(root, "haxelib.json");
		if (root.length == 0 || !Fs.existsSync(manifest) || !Fs.existsSync(Path.join(root, "src/reflaxe/ReflectCompiler.hx"))) {
			throw missingSdk("reflaxe 4.0.0-beta is not installed (haxelib install reflaxe 4.0.0-beta)");
		}
		try {
			if (JsonReader.from(JsonParser.parse(Fs.readFileSync(manifest).toString("utf8")), "reflaxe haxelib.json", "WPHX3600")
				.string("version", "WPHX3600") != "4.0.0-beta") {
				throw missingSdk("the installed reflaxe is not version 4.0.0-beta");
			}
		} catch (failure:CliFailure) {
			throw failure;
		} catch (failure:Exception) {
			throw missingSdk("the installed reflaxe haxelib.json is invalid");
		}
		return root;
	}

	static function missingSdk(message:String):CliFailure {
		return new CliFailure("WPHX3600", "the markup package cannot compile: " + message, 7, "haxe-typing-and-plan", null, [
			"Expose the WordPressHx SDK next to the CLI (scripts/scaffold/expose-browser-sdk.sh), run lix download in its packages/hxx directory, and install reflaxe 4.0.0-beta with haxelib."
		]);
	}

	static function invalid(message:String):CliFailure {
		return new CliFailure("WPHX3601", message, 6, "haxe-typing-and-plan", null, ["Report the markup package and the exact SDK; nothing was published."]);
	}

	static function removeTree(path:String):Void {
		if (!StringTools.startsWith(path, Path.join(Fs.realpathSync(Os.tmpdir()), TEMPORARY_PREFIX)) || !Fs.existsSync(path)) {
			return;
		}
		removeEntry(path);
	}

	static function removeEntry(path:String):Void {
		final stats = Fs.lstatSync(path);
		if (stats.isSymbolicLink() || stats.isFile()) {
			Fs.unlinkSync(path);
			return;
		}
		for (name in Fs.readdirSync(path)) {
			removeEntry(Path.join(path, name));
		}
		Fs.rmdirSync(path);
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : left > right ? 1 : 0;
	}
}
