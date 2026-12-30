package wordpresshx.cli.project;

import js.lib.Error;
import js.node.Buffer;
import js.node.ChildProcess.ChildProcessSpawnSyncResult;
import js.node.Fs;
import js.node.Os;
import js.node.Path;
import reflaxe.php.ir.PhpArrayEntry;
import reflaxe.php.ir.PhpExpr;
import reflaxe.php.ir.PhpFile;
import reflaxe.php.ir.PhpStmt;
import reflaxe.php.print.PhpPrinter;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.HaxeReport.HaxeError;
import wordpresshx.cli.MachinePaths;
import wordpresshx.cli.Content;
import wordpresshx.cli.closedjson.JsonValue;
import wordpresshx.cli.scaffold.ScaffoldJson;
import wordpresshx.plan.PhpTargetRules;
import wordpresshx.plan.PluginPlan;
import wordpresshx.plan.PluginPlanCodec;
import wordpresshx.plan.PluginPlanRules;
import wordpresshx.cli.SourceMapData;
import wordpresshx.cli.SourcePosition.SourceOrigin;
import wordpresshx.cli.project.PhpOrigins.PhpOrigin;
import wordpresshx.cli.project.PhpOrigins.PhpOriginFile;

using wordpresshx.cli.project.PluginPlanTools;

/** A Haxe static method that a generated public adapter calls: a hook or sanitize callback, a route handler, or a loader. */
private typedef PrivateEntryMethod = {
	final className:String;
	final methodName:String;
	final parameters:Array<PluginHookParameter>;

	/** Whether the method is a route handler that takes query values in its parameter `query`, right after `parameters`. */
	final query:Bool;

	/** Whether the method is a route handler that takes a JSON body in its parameter `body`, right after `parameters` and `query`. */
	final body:Bool;

	/**
		The settings objects the method takes after `parameters`, the query
		values and the body; the adapter builds each from the stored
		settings. A block's loader can also take attributes and context
		objects first, listed here in the order of the generated call.
	**/
	final settings:Array<PluginSettingsParameter>;

	/** The planned return type of a hook or sanitize callback; null for a route handler or a loader, whose result its adapter checks. */
	final result:Null<PluginHookValue>;

	/** The words of the closed set that the sanitize callback of a post meta field takes and returns; absent for every other method. */
	final ?choice:Null<Array<String>>;
}

private typedef PluginStockPhpFile = {
	final relativePath:String;
	final source:String;
	final sha256:String;
	final sizeBytes:Int;

	/** The Haxe line of each line (PhpOrigins); null when a later step dropped lines. */
	final origins:Null<Array<Null<PhpOrigin>>>;
}

/** Compile and audit one stock-Haxe closure behind the plugin's native hook adapter edge. */
class PluginPrivateRuntimeCompiler {
	/** The start of its temporary directories' names (PrivateTemporaryDirectory). */
	public static inline final TEMPORARY_PREFIX = "wordpresshx-private-php-";

	static inline final ENTRY_CLASS = "wordpresshx.privateentry.Entry";
	static inline final ENTRY_PATH = "wordpresshx/privateentry/Entry.hx";
	static inline final POSTS_PATH = "wordpresshx/privateentry/FormPosts.hx";
	static inline final POLYFILLS_FILE = "/_polyfills.php";
	static inline final REQUIRE_POLYFILLS = "require_once __DIR__.'/_polyfills.php';\n";

	/** The line at the end of a stock class file that gives the class's name in Haxe, which can differ from the file's. */
	static final HAXE_NAME = ~/^[A-Za-z0-9_]+::registerClass\([A-Za-z0-9_]+::class, '([^']+)'\);$/m;

	static final PHP_CLASS = ~/^[A-Za-z_][A-Za-z0-9_]*(?:\\[A-Za-z_][A-Za-z0-9_]*)*$/;

	/**
		The global functions that Haxe 4.3.7 declares where PHP lacks them.
		Where a plugin runs, all four exist: the plugin starts only with
		PHP's mbstring extension, which has the first three since PHP 7.2,
		and WordPress declares `str_starts_with` before it loads a plugin.
	**/
	static final EXPECTED_POLYFILLS = ["mb_chr", "mb_ord", "mb_scrub", "str_starts_with"];

	public static function compile(context:ProjectContext, plan:PluginPlan):PluginPrivateRuntime {
		final choices = choiceCallbacks(plan);
		final callbacks:Array<PrivateEntryMethod> = [
			for (callback in plan.privateCallbacks())
				{
					className: callback.className,
					methodName: callback.methodName,
					parameters: callback.parameters,
					query: false,
					body: false,
					settings: callback.settings,
					result: callback.returnType,
					choice: choices.get(callback.className + "." + callback.methodName)
				}
		];
		for (handler in plan.routeHandlers()) {
			callbacks.push({
				className: handler.className,
				methodName: handler.methodName,
				parameters: handler.parameters,
				query: handler.query != null,
				body: handler.body != null,
				settings: handler.settings,
				result: null
			});
		}
		for (loader in plannedLoaders(plan)) {
			callbacks.push({
				className: loader.loader.className,
				methodName: loader.loader.methodName,
				parameters: [],
				query: false,
				body: false,
				settings: loader.parameters,
				result: null
			});
		}
		if (PluginLoaderAdapter.returns(plan, ResponseRenderedContent)) {
			callbacks.push({
				className: PhpTargetRules.RENDERED_CLASS,
				methodName: PhpTargetRules.RENDERED_FUNCTION,
				parameters: [{name: "html", type: HookString}],
				query: false,
				body: false,
				settings: [],
				result: HookBool
			});
		}
		if (plan.takesPosts()) {
			callbacks.push({
				className: PhpTargetRules.HOOK_POSTS_CLASS,
				methodName: PhpTargetRules.HOOK_POSTS_FUNCTION,
				parameters: [{name: "post", type: HookWpPost}],
				query: false,
				body: false,
				settings: [],
				result: null
			});
		}
		for (postType in plan.formPostTypes()) {
			callbacks.push({
				className: PhpTargetRules.FORM_POSTS_CLASS,
				methodName: PhpTargetRules.formPostFunction(postType.name),
				parameters: [{name: "id", type: HookInt}],
				query: false,
				body: false,
				settings: [],
				result: null
			});
		}
		// A plugin whose only Haxe-owned behavior is a settings page, a post type or a taxonomy still
		// compiles: the adapter's settings and content methods ship with the private runtime.
		if (callbacks.length == 0 && plan.settingsPages.length == 0 && plan.postTypes.length == 0 && plan.taxonomies.length == 0 && plan.adminPages.length == 0) {
			invalid("private PHP compilation requires at least one compiler-resolved hook callback, route handler, sanitize callback, settings page, post type, taxonomy, or admin page");
		}
		assertNoEntryShadow(context);
		final identity = PluginPrivateRuntimeIdentity.derive(plan);
		final session = PluginCompilationRegistry.server(context.bootstrap.root);
		final root = compileRoot(session, "private");
		// The output is a new directory for every compile, also through the server: `-php` is no
		// define, so it keeps the server's cache, and a server still writing for a client that
		// gave up cannot put its files into this compile's output.
		final outputParent = session == null ? root : PrivateTemporaryDirectory.create(TEMPORARY_PREFIX);
		final outputRoot = Path.join(outputParent, "output");
		final planOutput = Path.join(root, "private-plugin-plan.json");
		final libraryClasses = Path.join(root, "library-classes.txt");
		final release = () -> {
			releaseRoot(session, root, [planOutput, libraryClasses]);
			if (session != null) {
				removeTemporary(outputParent);
			}
		};
		try {
			final sourceRoot = Path.join(root, "source");
			PluginMacroRuntime.syncProjectApi(sourceRoot);
			CompileServerSession.writeIfChanged(Path.join(sourceRoot, ENTRY_PATH), Buffer.from(entrySource(callbacks, plan), "utf8"));
			CompileServerSession.writeIfChanged(Path.join(sourceRoot, POSTS_PATH), Buffer.from(formPostsSource(plan), "utf8"));
			compileStock(context, session, plan, identity, sourceRoot, outputRoot, root, planOutput, libraryClasses, callbacks);
			final runtime = packageOutput(context, plan, callbacks, identity, sourceRoot, outputRoot,
				readTextFile(libraryClasses, "list of library classes").source.split("\n"));
			release();
			return runtime;
		} catch (failure:haxe.Exception) {
			release();
			throw failure;
		} catch (failure:Error) {
			release();
			throw failure;
		}
	}

	/**
		The private directory of one compile: when this build typed through the
		compile server, the directory `name` of its session, whose fixed paths
		keep the server's cache (CompileServerSession); else a new temporary
		directory.
	**/
	static function compileRoot(session:Null<CompileServerSession>, name:String):String {
		return session == null ? PrivateTemporaryDirectory.create(TEMPORARY_PREFIX) : session.directory(name);
	}

	/** Remove a temporary directory, or, in a session's directory, only the files this compile wrote. */
	static function releaseRoot(session:Null<CompileServerSession>, root:String, written:Array<String>):Void {
		if (session == null) {
			removeTemporary(root);
			return;
		}
		for (path in written) {
			CompileServerSession.removePath(path);
		}
	}

	static function compileStock(context:ProjectContext, session:Null<CompileServerSession>, plan:PluginPlan, identity:PluginPrivateRuntimeIdentity,
			sourceRoot:String, outputRoot:String, root:String, planOutput:String, libraryClasses:String, callbacks:Array<PrivateEntryMethod>):Void {
		// Through the server, ManagedCompiler checked the server's version against the project lock
		// when it started, so only a direct compile asks `haxe` for its version.
		if (session == null && CompilerRunner.version("haxe") != "4.3.7") {
			invalid("private PHP compilation requires the authenticated Haxe 4.3.7 compiler");
		}
		// Every path is absolute, and the compile runs in an empty directory: Haxe
		// searches its working directory as a class path, so in the project root a
		// file such as wordpresshx/api/_php/Std.hx, or a standard-library name,
		// would shadow the API's PHP code without being in a source root.
		final sourceRoots = [
			for (root in context.bootstrap.sourceRoots)
				Path.resolve(context.bootstrap.root, root).split("\\").join("/")
		];
		final arguments = ["-cp", sourceRoot];
		for (root in sourceRoots) {
			arguments.push("-cp");
			arguments.push(root);
		}
		arguments.push("-main");
		arguments.push(ENTRY_CLASS);
		arguments.push("-php");
		arguments.push(outputRoot);
		for (define in [
			"wordpress-hx-project-id=" + plan.slug,
			"wordpress-hx-profile=" + plan.profile,
			"wordpress-hx-source-roots=" + sourceRoots.join(","),
			"wordpress-hx-plan-output=" + planOutput,
			"php-prefix=" + identity.prefix,
			"php-front=stock-front.php",
			"php-lib=runtime",
			"real-position",
			// Writes a map beside each class and changes no PHP.
			"source-map"
		]) {
			arguments.push("-D");
			arguments.push(define);
		}
		arguments.push("-dce");
		arguments.push("full");
		// First of the init macros, as in the typing compile: no other one may load a project module before.
		arguments.push("--macro");
		arguments.push("wordpresshx.WordPress.retypeProjectSources()");
		for (argument in CompilerRunner.serverArguments(context)) {
			arguments.push(argument);
		}
		// The adapters pass the planned WordPress values and then a settings object for each
		// planned settings class, so the real methods must take exactly those parameters. A post
		// is planned as the `HookPost` that a callback takes; the API's own function that makes it
		// takes the `WP_Post` itself.
		arguments.push("-D");
		arguments.push("wordpress-hx-private-callbacks=" + [
			for (callback in callbacks)
				if (callback.className != PhpTargetRules.HOOK_POSTS_CLASS) plannedEntry(callback)
		].join(";"));
		// PHP passes the sanitize callback of a closed set one of its planned words, so the real
		// method must take a set of exactly those.
		final choices = [
			for (callback in callbacks) {
				final words = callback.choice;
				if (words != null) callback.className
					+ "."
					+ callback.methodName
					+ "="
					+ RestRules.responseSignature(ResponseStringEnum(words), false);
			}
		];
		if (choices.length > 0) {
			arguments.push("-D");
			arguments.push("wordpress-hx-private-choices=" + choices.join(";"));
		}
		// The REST adapters check each answer against its planned type, so the real
		// handlers must return exactly that type, and read the query values and decode
		// each JSON body into its planned record, so the real handlers must take exactly
		// those records.
		final handlers = plan.routeHandlers();
		final queries = [
			for (handler in handlers) {
				final query = handler.query;
				if (query != null) handler.className + "." + handler.methodName + "=" + RestRules.querySignature(query);
			}
		];
		if (queries.length > 0) {
			arguments.push("-D");
			arguments.push("wordpress-hx-private-queries=" + queries.join(";"));
		}
		final bodies = [
			for (handler in handlers) {
				final body = handler.body;
				if (body != null) handler.className + "." + handler.methodName + "=" + RestRules.bodySignature(body);
			}
		];
		if (bodies.length > 0) {
			arguments.push("-D");
			arguments.push("wordpress-hx-private-bodies=" + bodies.join(";"));
		}
		if (handlers.length > 0) {
			arguments.push("-D");
			arguments.push("wordpress-hx-private-responses=" + [
				for (handler in handlers)
					handler.className
					+ "."
					+ handler.methodName
					+ "="
					+ RestRules.responseSignature(handler.response, handler.nullable)].join(";"));
		}
		// The markup adapters check each loader's result against its planned type, so the
		// real loaders must return exactly that type.
		final loaders = plannedLoaders(plan);
		if (loaders.length > 0) {
			arguments.push("-D");
			arguments.push("wordpress-hx-private-loader-results=" + [
				for (loader in loaders)
					loader.loader.className
					+ "."
					+ loader.loader.methodName
					+ "="
					+ RestRules.responseSignature(loader.loader.result, false)].join(";"));
		}
		// Conditional fields can change the stock PHP constructor even when the class name stays the same.
		final contexts = [
			for (block in plan.blocks)
				if (block.render != null && block.render.loader != null && block.render.loader.contextName != null) PluginPlanCodec.contextLine(block)
		];
		if (contexts.length != 0) {
			final path = Path.join(root, "planned-contexts.txt");
			CompileServerSession.writeIfChanged(path, Buffer.from(contexts.join("\n") + "\n", "utf8"));
			arguments.push("-D");
			arguments.push("wordpress-hx-planned-contexts=" + path);
		}
		// The action adapters build each form object from the planned fields in order, so the
		// real form classes must declare exactly those.
		final forms = [
			for (action in plan.adminActions())
				action.form + "=" + PluginPlanRules.formSignature(action.fields)
		];
		if (forms.length > 0) {
			arguments.push("-D");
			arguments.push("wordpress-hx-private-forms=" + forms.join(";"));
		}
		// Posts.find, Posts.list and Terms.forPost read the names that the generated registration
		// uses from the plan (TypedReadMacros), since this compile does not type the declaration.
		final plannedContent = Path.join(root, "planned-content.txt");
		CompileServerSession.writeIfChanged(plannedContent, Buffer.from(PluginPlanCodec.contentText(plan.postTypes, plan.taxonomies), "utf8"));
		arguments.push("-D");
		arguments.push("wordpress-hx-planned-content=" + plannedContent);
		// The published posts of these are not for everybody (PhpTypedReads.hidden).
		final hidden = [for (postType in plan.postTypes) if (postType.hiddenFromVisitors) postType.name];
		if (hidden.length > 0) {
			arguments.push("-D");
			arguments.push("wordpress-hx-hidden-post-types=" + hidden.join(","));
		}
		arguments.push("--macro");
		arguments.push("wordpresshx.WordPress.checkPrivateCallbacks()");
		// PHPStan checks the PHP of the plugin's own functions, and stock Haxe leaves the end of a complete `return switch` open.
		arguments.push("--macro");
		arguments.push("wordpresshx._internal.ReturnSwitchMacros.nameResults()");
		arguments.push("-D");
		arguments.push("wordpress-hx-library-classes=" + libraryClasses);
		arguments.push("--macro");
		arguments.push("wordpresshx._internal.LibraryClasses.write()");
		final workingDirectory = emptyWorkingDirectory(context, root);
		final result = CompilerRunner.compileHaxe(session, "private PHP", arguments, workingDirectory, 120000, Path.join(outputRoot, "stock-front.php"),
			() -> {
				// Haxe writes the front controller last.
				CompileServerSession.removePath(outputRoot);
			});
		if (result.error != null) {
			invalid("could not start the exact Haxe compiler for the private PHP closure");
		}
		if (result.status != 0) {
			compileFailure(context, result, workingDirectory, root, "private PHP typing failed");
		}
	}

	static function packageOutput(context:ProjectContext, plan:PluginPlan, callbacks:Array<PrivateEntryMethod>, derived:PluginPrivateRuntimeIdentity,
			sourceRoot:String, outputRoot:String, libraryClasses:Array<String>):PluginPrivateRuntime {
		requireDirectory(outputRoot, "stock Haxe output");
		final topLevel = Fs.readdirSync(outputRoot);
		topLevel.sort(compareText);
		if (topLevel.join("\n") != "runtime\nstock-front.php") {
			invalid("stock Haxe output inventory changed outside its front/runtime split");
		}
		final frontPath = Path.join(outputRoot, "stock-front.php");
		final front = readTextFile(frontPath, "stock Haxe front controller");
		for (hazard in ["set_include_path", "stream_resolve_include_path", "spl_autoload_register"]) {
			if (front.source.indexOf(hazard) < 0) {
				invalid("stock Haxe front controller no longer exposes the audited ownership hazard " + hazard);
			}
		}
		final runtimeRoot = Path.join(outputRoot, "runtime");
		requireDirectory(runtimeRoot, "stock Haxe runtime");
		final stockFiles = readTree(runtimeRoot, path -> originFile(context, sourceRoot, path));
		final haxeNames = [
			for (file in stockFiles)
				if (HAXE_NAME.match(file.source)) file.relativePath => HAXE_NAME.matched(1)
		];
		final identity = derived.compiled([for (path => name in haxeNames) name => phpClassOf(path)]);
		final entryRelative = identity.prefixPath + "/" + ENTRY_CLASS.split(".").join("/") + ".php";
		final callbackFiles = callbackFileMethods(identity, callbacks);
		final observedCallbackFiles = new Map<String, Bool>();
		var entryObserved = false;
		var polyfillsLeftOut = false;
		final packaged:Array<PluginStockPhpFile> = [];
		final classmap = new Map<String, String>();
		// The stock compile types the markup package by signature only (WordPress.markupLane);
		// none of its classes may survive into this runtime.
		final markupPackage = PluginMarkupCompiler.packageName(context) + ".";
		for (file in stockFiles) {
			validateNoLocalPath(context, sourceRoot, file);
			final haxeName = haxeNames.get(file.relativePath);
			if (haxeName != null && StringTools.startsWith(haxeName, markupPackage)) {
				invalid("stock Haxe emitted a class of the markup package, which only reflaxe.php compiles: " + file.relativePath);
			}
			if (file.relativePath == entryRelative) {
				entryObserved = true;
				continue;
			}
			final methods = callbackFiles.get(file.relativePath);
			if (methods != null) {
				observedCallbackFiles.set(file.relativePath, true);
				for (method in methods) {
					if (file.source.indexOf("function " + method + " (") < 0) {
						invalid("stock Haxe omitted the compiler-resolved private callback method " + method);
					}
				}
			}
			if (StringTools.endsWith(file.relativePath, POLYFILLS_FILE)) {
				validatePolyfills(file);
				continue;
			}
			if (!StringTools.startsWith(file.relativePath, identity.prefixPath + "/")) {
				invalid("stock Haxe runtime file escaped the derived private prefix: " + file.relativePath);
			}
			final className = phpClassOf(file.relativePath);
			if (!PHP_CLASS.match(className) || classmap.exists(className)) {
				invalid("stock Haxe emitted an invalid or duplicate private class identity: " + className);
			}
			validateDeclaration(file, className);
			classmap.set(className, file.relativePath);
			final guarded = stopWithoutWordPress(file, className);
			final shipped = guarded.source.indexOf(REQUIRE_POLYFILLS) < 0 ? guarded : withoutPolyfills(guarded);
			polyfillsLeftOut = polyfillsLeftOut || shipped != guarded;
			packaged.push(haxeName != null && libraryClasses.contains(haxeName) ? withoutDocComments(shipped) : shipped);
		}
		var callbacksObserved = true;
		for (relative in callbackFiles.keys()) {
			callbacksObserved = callbacksObserved && observedCallbackFiles.exists(relative);
		}
		if (!entryObserved || !callbacksObserved || !polyfillsLeftOut || classmap.keys().hasNext() == false) {
			invalid("private PHP closure omitted its derived entry, a callback, class map, or the line that loads Haxe's polyfills");
		}
		for (file in packaged) {
			validateReferences(file, identity, classmap);
		}
		final privateClasses = privateCallbackClasses(identity, callbacks);
		for (privateClass in privateClasses) {
			if (!classmap.exists(privateClass)) {
				invalid("compiler-resolved private callback class is absent from the authoritative class map: " + privateClass);
			}
		}
		// The adapter builds each settings object a private method takes with `new`.
		for (callback in callbacks) {
			for (setting in callback.settings) {
				if (!classmap.exists(identity.phpClass(setting.className))) {
					invalid("settings class is absent from the authoritative class map: " + identity.phpClass(setting.className));
				}
			}
		}
		// The REST adapter builds the record of the query values and the records of a JSON
		// body with `new HxAnon`, and a body's arrays with `Array_hx::wrap`.
		final runtimeClasses = (Lambda.exists(callbacks,
			callback -> callback.body) ? [PluginRestAdapter.ANONYMOUS_CLASS, PluginRestAdapter.ARRAY_CLASS] : Lambda.exists(callbacks,
				callback -> callback.query) ? [PluginRestAdapter.ANONYMOUS_CLASS] : []);
		for (runtimeClass in runtimeClasses) {
			if (!classmap.exists(identity.phpClass(runtimeClass))) {
				invalid("stock Haxe runtime class is absent from the authoritative class map: " + identity.phpClass(runtimeClass));
			}
		}
		final classmapSource = classmapSource(classmap);
		final runtimeFiles = [
			for (file in packaged)
				new PluginEmittedFile(PrivateRuntime, "private-runtime/" + file.relativePath, "private/wordpresshx/runtime/" + file.relativePath, file.source,
					null, file.origins)
		];
		final classmapFile = new PluginEmittedFile(PrivateClassmap, "private-classmap", "private/wordpresshx/classmap.php", classmapSource);
		var privatePhpBytes = classmapFile.bytes.length;
		for (file in runtimeFiles) {
			privatePhpBytes += file.bytes.length;
		}
		final privatePhpFileCount = runtimeFiles.length + 1;
		final manifestSource = manifest(plan, callbackFiles, identity, privateClasses, front.sha256, packaged, classmapFile, classmap, privatePhpFileCount,
			privatePhpBytes);
		final files = runtimeFiles.concat([
			classmapFile,
			new PluginEmittedFile(PrivateManifest, "private-runtime-manifest", "private/wordpresshx/runtime-manifest.v2.json", manifestSource)
		]);
		return new PluginPrivateRuntime(identity, privateClasses, front.sha256, countKeys(classmap), privatePhpFileCount, privatePhpBytes, files);
	}

	/** The class that a stock PHP file declares, from the file's path. */
	static function phpClassOf(relativePath:String):String {
		return relativePath.substr(0, relativePath.length - ".php".length).split("/").join("\\");
	}

	/** Private runtime file of each callback class, with the callback methods it must declare. */
	static function callbackFileMethods(identity:PluginPrivateRuntimeIdentity, callbacks:Array<PrivateEntryMethod>):Map<String, Array<String>> {
		final files = new Map<String, Array<String>>();
		for (callback in callbacks) {
			final relative = identity.phpClass(callback.className).split("\\").join("/") + ".php";
			final methods = files.get(relative);
			if (methods == null) {
				files.set(relative, [callback.methodName]);
			} else {
				methods.push(callback.methodName);
			}
		}
		return files;
	}

	static function privateCallbackClasses(identity:PluginPrivateRuntimeIdentity, callbacks:Array<PrivateEntryMethod>):Array<String> {
		final classes:Array<String> = [];
		for (callback in callbacks) {
			final privateClass = identity.phpClass(callback.className);
			if (classes.indexOf(privateClass) < 0) {
				classes.push(privateClass);
			}
		}
		classes.sort(compareText);
		return classes;
	}

	static function classmapSource(classmap:Map<String, String>):String {
		final names = [for (name in classmap.keys()) name];
		names.sort(compareText);
		final entries:Array<PhpArrayEntry> = [
			for (name in names)
				{
					key: PhpString(name),
					value: PhpBinop(".", PhpMagicConst("__DIR__"), PhpString("/runtime/" + requiredMapValue(classmap, name)))
				}
		];
		return new PhpPrinter().printFile(new PhpFile("private/wordpresshx/classmap.php", null, true, [], [
			PhpIf(PhpNot(PhpFunctionCall("defined", [PhpString("ABSPATH")])), [PhpReturn(PhpBool(false))]),
			PhpReturn(PhpLongArray(entries))
		])).source;
	}

	static function manifest(plan:PluginPlan, callbackFiles:Map<String, Array<String>>, identity:PluginPrivateRuntimeIdentity, privateClasses:Array<String>,
			frontSha256:String, runtimeFiles:Array<PluginStockPhpFile>, classmapFile:PluginEmittedFile, classmap:Map<String, String>, privatePhpFileCount:Int,
			privatePhpBytes:Int):String {
		final inventory:Array<JsonValue> = [];
		for (file in runtimeFiles) {
			final isCallback = callbackFiles.exists(file.relativePath);
			inventory.push(ScaffoldJson.object([
				ScaffoldJson.field("bytes", ScaffoldJson.number(file.sizeBytes)),
				ScaffoldJson.field("componentIds",
					ScaffoldJson.array(isCallback ? [
						ScaffoldJson.text("project-private-haxe"),
						ScaffoldJson.text("haxe-4.3.7-stdlib")
					] : [ScaffoldJson.text("haxe-4.3.7-stdlib")])),
				ScaffoldJson.field("licenseExpression", ScaffoldJson.text(isCallback ? plan.license : "MIT")),
				ScaffoldJson.field("path", ScaffoldJson.text("private/wordpresshx/runtime/" + file.relativePath)),
				ScaffoldJson.field("reason", ScaffoldJson.text(isCallback ? "typed-private-callback-root" : "stock-haxe-private-dependency-closure")),
				ScaffoldJson.field("sha256", ScaffoldJson.text(file.sha256))
			]));
		}
		return ScaffoldJson.document(ScaffoldJson.object([
			ScaffoldJson.field("autoload", ScaffoldJson.object([
				ScaffoldJson.field("classCount", ScaffoldJson.number(countKeys(classmap))),
				ScaffoldJson.field("classmapPath", ScaffoldJson.text(classmapFile.relativePath)),
				ScaffoldJson.field("classmapSha256", ScaffoldJson.text(classmapFile.sha256)),
				ScaffoldJson.field("mechanism", ScaffoldJson.text("package-local-authoritative-classmap")),
				ScaffoldJson.field("processIncludePathMutation", ScaffoldJson.boolean(false)),
				ScaffoldJson.field("rootPath", ScaffoldJson.text("includes/autoload.php"))
			])),
			ScaffoldJson.field("compiler", ScaffoldJson.object([
				ScaffoldJson.field("dce", ScaffoldJson.text("full-derived-hook-callback-entry")),
				ScaffoldJson.field("haxeVersion", ScaffoldJson.text("4.3.7")),
				ScaffoldJson.field("positionMode", ScaffoldJson.text("real-position-no-local-paths")),
				ScaffoldJson.field("target", ScaffoldJson.text("php"))
			])),
			ScaffoldJson.field("composer", ScaffoldJson.object([
				ScaffoldJson.field("lockPath", NullValue),
				ScaffoldJson.field("manifestPath", NullValue),
				ScaffoldJson.field("runtimePackages", ScaffoldJson.array([])),
				ScaffoldJson.field("status", ScaffoldJson.text("absent-no-runtime-dependencies")),
				ScaffoldJson.field("vendorPath", NullValue)
			])),
			ScaffoldJson.field("evidence",
				ScaffoldJson.object([
					ScaffoldJson.field("architectureReceipt", ScaffoldJson.text("ADR-018-RUNTIME-SUPPORT-PACKAGING")),
					ScaffoldJson.field("productionIntegration", ScaffoldJson.text("sdk-024-production-path"))
				])),
			ScaffoldJson.field("moduleId", ScaffoldJson.text(identity.moduleId)),
			ScaffoldJson.field("packageVersion", ScaffoldJson.text(plan.version)),
			ScaffoldJson.field("privateClosure", ScaffoldJson.object([
				ScaffoldJson.field("callbackClasses", ScaffoldJson.array([for (privateClass in privateClasses) ScaffoldJson.text(privateClass)])),
				ScaffoldJson.field("files", ScaffoldJson.array(inventory)),
				ScaffoldJson.field("privatePhpBytes", ScaffoldJson.number(privatePhpBytes)),
				ScaffoldJson.field("privatePhpFileCount", ScaffoldJson.number(privatePhpFileCount))
			])),
			ScaffoldJson.field("privateNamespace", ScaffoldJson.object([
				ScaffoldJson.field("canonicalSchema", ScaffoldJson.text(PluginPrivateRuntimeIdentity.SCHEMA)),
				ScaffoldJson.field("derivationSha256", ScaffoldJson.text(identity.derivationSha256)),
				ScaffoldJson.field("digestBitsRetained", ScaffoldJson.number(96)),
				ScaffoldJson.field("haxeDefine", ScaffoldJson.text("php-prefix")),
				ScaffoldJson.field("value", ScaffoldJson.text(identity.prefix))
			])),
			ScaffoldJson.field("projectId", ScaffoldJson.text(identity.projectId)),
			ScaffoldJson.field("publicBoundary", ScaffoldJson.object([
				ScaffoldJson.field("adapterClass", ScaffoldJson.text(plan.php.namespace + "\\PrivateBridge")),
				ScaffoldJson.field("adapterMethods", ScaffoldJson.array([for (signature in adapterSignatures(plan)) ScaffoldJson.text(signature)])),
				ScaffoldJson.field("privateNamesAllowedInPublicAbi", ScaffoldJson.boolean(false))
			])),
			ScaffoldJson.field("sbom",
				ScaffoldJson.object([
					ScaffoldJson.field("components",
						ScaffoldJson.array([
							component("haxe-4.3.7-stdlib", "MIT", "pending-qualified-review"),
							component("project-private-haxe", plan.license, "project-declared"),
							component("repository-original-work", "GPL-2.0-or-later", "owner-decision")
						])),
					ScaffoldJson.field("publicationBlocked", ScaffoldJson.boolean(true)),
					ScaffoldJson.field("status", ScaffoldJson.text("artifact-inventoried-qualified-review-required"))
				])),
			ScaffoldJson.field("schema", ScaffoldJson.text("wordpress-hx.private-runtime-manifest.v2")),
			ScaffoldJson.field("stockFrontController", ScaffoldJson.object([
				ScaffoldJson.field("packaged", ScaffoldJson.boolean(false)),
				ScaffoldJson.field("reason", ScaffoldJson.text("process-global-include-path-and-unbounded-resolver")),
				ScaffoldJson.field("sha256", ScaffoldJson.text(frontSha256))
			]))
		]), true);
	}

	/** Public adapter method signatures: hook callbacks, then route handlers, then permission checks. */
	static function adapterSignatures(plan:PluginPlan):Array<String> {
		// Sanitize callbacks are listed by PluginSettingsAdapter.signatures; markup callbacks call reflaxe.php classes.
		final signatures = [
			for (callback in plan.callbacks())
				if (callback.returnType != HookMarkup) adapterSignature(plan, callback)
		];
		for (handler in plan.routeHandlers()) {
			signatures.push(PluginRestAdapter.handlerSignature(handler));
		}
		for (capability in plan.capabilities()) {
			signatures.push(PluginRestAdapter.permissionSignature(capability));
		}
		return signatures.concat(PluginAbilityAdapter.signatures(plan))
			.concat(PluginSettingsAdapter.signatures(plan))
			.concat(PluginContentAdapter.signatures(plan))
			.concat(PluginNoticeAdapter.signatures(plan))
			.concat(PluginAdminPageAdapter.signatures(plan));
	}

	/** The adapter method takes only the hook's arguments; settings objects come from the options. */
	static function adapterSignature(plan:PluginPlan, callback:PluginHookCallback):String {
		return callback.methodName
			+ "("
			+ [for (parameter in callback.parameters) phpTypeName(parameter.type)].join(",") + "):" + phpTypeName(callback.returnType);
	}

	static function phpTypeName(type:PluginHookValue):String {
		return switch type {
			case HookString: "string";
			case HookInt: "int";
			case HookBool: "bool";
			case HookVoid: "void";
			case HookWpPost: "WP_Post";
			case HookMarkup: "string";
		};
	}

	static function component(id:String, licenseExpression:String, review:String):JsonValue {
		return ScaffoldJson.object([
			ScaffoldJson.field("id", ScaffoldJson.text(id)),
			ScaffoldJson.field("licenseExpression", ScaffoldJson.text(licenseExpression)),
			ScaffoldJson.field("review", ScaffoldJson.text(review))
		]);
	}

	/** A plugin leaves the file out, so it must declare no function that a plugin could miss. */
	static function validatePolyfills(file:PluginStockPhpFile):Void {
		final functions:Array<String> = [];
		final pattern = ~/\bfunction\s+([A-Za-z_][A-Za-z0-9_]*)\s*\(/g;
		var offset = 0;
		while (pattern.matchSub(file.source, offset)) {
			functions.push(pattern.matched(1));
			final position = pattern.matchedPos();
			offset = position.pos + position.len;
		}
		if (functions.join("\n") != EXPECTED_POLYFILLS.join("\n")) {
			invalid("stock Haxe global polyfill function inventory changed");
		}
	}

	/**
		`php.Boot` without the line that loads Haxe's polyfills. The file
		would declare global functions, which another plugin could have
		declared in another way, for functions that always exist here. The
		comment in its place keeps the file's other lines at their numbers.
	**/
	static function withoutPolyfills(file:PluginStockPhpFile):PluginStockPhpFile {
		final source = StringTools.replace(file.source, REQUIRE_POLYFILLS,
			"// wphx leaves out Haxe's _polyfills.php: PHP's mbstring extension and WordPress have its functions.\n");
		// Plugin Check treats Boot's exception arguments as HTML output. Keep the
		// exception values intact and exempt only the complete throw statements
		// in this stock library file. Inline comments preserve line numbers.
		final lines = source.split("\n");
		for (index in 0...lines.length) {
			final text = StringTools.trim(lines[index]);
			if (StringTools.startsWith(text, "throw ") && StringTools.endsWith(text, ";")) {
				lines[index] += " // phpcs:ignore WordPress.Security.EscapeOutput.ExceptionNotEscaped -- Exception arguments are not HTML output.";
			}
		}
		return changedFile(file, lines.join("\n"), file.origins);
	}

	static function validateDeclaration(file:PluginStockPhpFile, className:String):Void {
		final parts = className.split("\\");
		final name = parts.pop();
		final namespace = parts.join("\\");
		if (name == null
			|| file.source.indexOf("namespace " + namespace + ";") < 0
			|| !new EReg("\\b(?:class|interface|trait)\\s+" + name + "\\b", "").match(file.source)) {
			invalid("stock Haxe file does not declare its path-derived private class: " + file.relativePath);
		}
	}

	/**
		The class file with a line that ends it when WordPress is not loaded.
		Every file of a plugin has a URL. A stock Haxe class file calls
		`Boot::registerClass` when it loads, so a request for its URL ended in
		a fatal error, whose message names the file's path on the server and
		which adds a line to the PHP error log. The line takes the place of
		the empty one after the namespace, so the file's other lines keep
		their numbers. It has the form that WordPress.org's Plugin Check
		looks for.
	**/
	static function stopWithoutWordPress(file:PluginStockPhpFile, className:String):PluginStockPhpFile {
		final declaration = "namespace " + className.substr(0, className.lastIndexOf("\\")) + ";\n";
		final parts = file.source.split(declaration + "\n");
		if (parts.length != 2) {
			invalid("stock Haxe file has no empty line after its namespace: " + file.relativePath);
		}
		return changedFile(file, parts.join(declaration + "if (!defined('ABSPATH')) { return; }\n"), file.origins);
	}

	/**
		The class file of a library without its doc comments. Haxe copies
		them into the PHP, where they were a third of a plugin's private
		files, and none is about the plugin. Every other class keeps its
		comments, which can hold a copyright notice. Haxe writes such a
		comment on lines of its own, whose first and last have only its
		marks, and writes a line break in a string as `\n`. The first comment,
		which names Haxe, is before the namespace and stays.
	**/
	static function withoutDocComments(file:PluginStockPhpFile):PluginStockPhpFile {
		var inside = false;
		var namespaced = false;
		final kept:Array<String> = [];
		for (line in file.source.split("\n")) {
			final text = StringTools.ltrim(line);
			namespaced = namespaced || StringTools.startsWith(line, "namespace ");
			if (namespaced && text == "/**") {
				inside = true;
			}
			if (!inside) {
				kept.push(line);
			} else if (text == "*/") {
				inside = false;
			}
		}
		if (inside) {
			invalid("stock Haxe file has a doc comment without an end: " + file.relativePath);
		}
		return changedFile(file, kept.join("\n"), null);
	}

	static function changedFile(file:PluginStockPhpFile, source:String, origins:Null<Array<Null<PhpOrigin>>>):PluginStockPhpFile {
		final bytes = Buffer.from(source, "utf8");
		return {
			relativePath: file.relativePath,
			source: source,
			sha256: wordpresshx.cli.ownership.OwnershipJson.digest(bytes),
			sizeBytes: bytes.length,
			origins: origins
		};
	}

	static function validateReferences(file:PluginStockPhpFile, identity:PluginPrivateRuntimeIdentity, classmap:Map<String, String>):Void {
		final privatePrefix = identity.prefix.split(".").join("\\") + "\\";
		final absoluteNeedle = "\\" + privatePrefix;
		var offset = 0;
		while (true) {
			final start = file.source.indexOf(absoluteNeedle, offset);
			if (start < 0) {
				break;
			}
			var end = start + 1;
			while (end < file.source.length && isClassCharacter(file.source.charCodeAt(end))) {
				end++;
			}
			final reference = file.source.substr(start + 1, end - start - 1);
			if (!classmap.exists(reference)) {
				invalid("private PHP closure references a class outside its authoritative map: " + reference);
			}
			offset = end;
		}
	}

	static function isClassCharacter(code:Int):Bool {
		return (code >= 65 && code <= 90) || (code >= 97 && code <= 122) || (code >= 48 && code <= 57) || code == 92 || code == 95;
	}

	static function validateNoLocalPath(context:ProjectContext, sourceRoot:String, file:PluginStockPhpFile):Void {
		if (file.source.indexOf(context.bootstrap.root) >= 0 || file.source.indexOf(sourceRoot) >= 0) {
			invalid("private PHP output leaked the local checkout path: " + file.relativePath);
		}
		for (hazard in ["set_include_path", "stream_resolve_include_path"]) {
			if (file.source.indexOf(hazard) >= 0) {
				invalid("private PHP runtime retained a process-global loader hazard: " + hazard);
			}
		}
	}

	/** The Haxe file of a source in Haxe's map, whose `path` is absolute, as the class paths of the compile are. */
	static function originFile(context:ProjectContext, sourceRoot:String, path:String):PhpOriginFile {
		final absolute = path.split("\\").join("/");
		final below = (folder:String) -> {
			final start = folder.split("\\").join("/") + "/";
			StringTools.startsWith(absolute, start) ? absolute.substr(start.length) : null;
		};
		for (root in context.bootstrap.sourceRoots) {
			final own = below(Path.resolve(context.bootstrap.root, root));
			if (own != null) {
				return {path: root + "/" + own, project: true};
			}
		}
		final standard = absolute.lastIndexOf("/std/");
		return {
			path: below(sourceRoot) ?? (standard >= 0 ? absolute.substr(standard + "/std/".length) : Path.basename(absolute)),
			project: false
		};
	}

	static function readTree(root:String, originFile:(path:String) -> PhpOriginFile):Array<PluginStockPhpFile> {
		final paths:Array<String> = [];
		collectFiles(root, "", paths);
		paths.sort(compareText);
		final result:Array<PluginStockPhpFile> = [];
		for (relative in paths) {
			if (StringTools.endsWith(relative, ".php.map")) {
				continue;
			}
			if (!StringTools.endsWith(relative, ".php")) {
				invalid("stock Haxe runtime emitted a non-PHP file: " + relative);
			}
			final file = readTextFile(Path.join(root, relative), "stock Haxe runtime file");
			result.push({
				relativePath: relative,
				source: file.source,
				sha256: file.sha256,
				sizeBytes: file.sizeBytes,
				// The polyfill file is of no class, so it has no map.
				origins: paths.contains(relative + ".map") ? PhpOrigins.fromHaxe(readMap(Path.join(root, relative + ".map")), file.source, originFile) : null
			});
		}
		return result;
	}

	static function readMap(path:String):SourceMapData {
		try {
			return SourceMapData.parse(Fs.readFileSync(path, "utf8"), "the source map of stock Haxe", "WPHX5200");
		} catch (_:haxe.Exception) {
			return invalid("stock Haxe wrote a source map that wphx cannot read: " + Path.basename(path));
		}
	}

	static function collectFiles(root:String, relative:String, paths:Array<String>):Void {
		final absolute = relative.length == 0 ? root : Path.join(root, relative);
		final stats = Fs.lstatSync(absolute);
		if (stats.isSymbolicLink()) {
			invalid("stock Haxe output contains a symbolic link");
		}
		if (stats.isFile()) {
			paths.push(relative);
			return;
		}
		if (!stats.isDirectory()) {
			invalid("stock Haxe output contains a special filesystem entry");
		}
		final names = Fs.readdirSync(absolute);
		names.sort(compareText);
		for (name in names) {
			collectFiles(root, relative.length == 0 ? name : relative + "/" + name, paths);
		}
	}

	static function readTextFile(path:String, label:String):{source:String, sha256:String, sizeBytes:Int} {
		final stats = Fs.lstatSync(path);
		if (stats.isSymbolicLink() || !stats.isFile()) {
			invalid(label + " is not a regular file");
		}
		final bytes = Fs.readFileSync(path);
		final source = bytes.toString("utf8");
		if (Buffer.compareBuffers(bytes, Buffer.from(source, "utf8")) != 0) {
			invalid(label + " is not canonical UTF-8");
		}
		return {source: source, sha256: wordpresshx.cli.ownership.OwnershipJson.digest(bytes), sizeBytes: bytes.length};
	}

	/**
		`Posts.find` for each post type that a form names, so a form's post is
		read with the checks and the post meta of every other typed read.
	**/
	static function formPostsSource(plan:PluginPlan):String {
		return "package wordpresshx.privateentry;\n\n"
			+ "/** Reads the posts that the forms of the plugin's admin pages name. */\n"
			+ "final class FormPosts {\n"
			+ [
				for (postType in plan.formPostTypes())
					"\tpublic static function "
					+ PhpTargetRules.formPostFunction(postType.name)
					+ "(id:Int):Null<wordpresshx.api.PostOf<"
					+ postType.className
					+ ">> {\n\t\treturn wordpresshx.api.Posts.find("
					+ postType.className
					+ ", id);\n\t}\n"].join("\n") + "}\n";
	}

	/** The words of the closed set that the sanitize callback of a post meta field takes, for each such callback, by `<class>.<method>`. */
	static function choiceCallbacks(plan:PluginPlan):Map<String, Array<String>> {
		final result = new Map<String, Array<String>>();
		for (postType in plan.postTypes) {
			for (meta in postType.meta) {
				switch meta.kind {
					case ChoiceMeta(_, words) if (meta.sanitize != null):
						result.set(meta.sanitize.className + "." + meta.sanitize.methodName, words);
					case _:
				}
			}
		}
		return result;
	}

	static function entrySource(callbacks:Array<PrivateEntryMethod>, plan:PluginPlan):String {
		// A form class has no defaults, so its object names each field.
		final forms = [
			for (action in plan.adminActions())
				action.form => "{" + [
					for (field in action.fields)
						field.name + ": " + switch field.type {
							case FormValue(type): placeholder(type);
							case FormPost(className): PhpTargetRules.FORM_POSTS_CLASS
								+ "."
								+ PhpTargetRules.formPostFunction(plan.postTypeOf(className).name)
								+ "(0)";
						}
				].join(", ") + "}"
		];
		final calls = [
			for (callback in callbacks) // The plan has the words of a closed set, not its Haxe type, so its method is named, not called.
				callback.choice != null ? "\t\tkeep("
					+ callback.className
					+ "."
					+ callback.methodName
					+ ");\n" : "\t\t"
					+ callback.className
					+ "."
					+ callback.methodName
					+ "("
					+ [for (parameter in callback.parameters) placeholder(parameter.type)].concat(callback.query ? ["null"] : [])
						.concat(callback.body ? ["null"] : [])
						.concat([
							// A settings class is a @:structInit class whose fields all have defaults.
							for (setting in callback.settings)
								forms.get(setting.className) ?? "{}"
						])
						.join(", ") + ");\n"];
		return "package wordpresshx.privateentry;\n\n"
			+ "/** Compiler-owned reachability root; the generated PHP file is discarded. */\n"
			+ "final class Entry {\n"
			+ "\tpublic static function main():Void {\n"
			+ calls.join("")
			+ "\t}\n\n"
			+ "\tstatic function keep<T>(sanitize:T->T):Void {}\n"
			+ "}\n";
	}

	/**
		The plan check, run on every plugin build: a compile without output of
		the configured entry point, which declares the plugin, with the plan's
		settings as `PluginPlanCodec.settingsText` writes them.
		`WordPress.plugin` compares them with what it derives from the source,
		and `WordPress.checkPlannedPlugin` fails the compile when the entry
		point declared no plugin. The adapter builds settings objects from the
		plan's fields in order, registers the plan's defaults, and calls the
		plan's sanitize methods, and the plan reader cannot tell which class
		field a planned value comes from, so a rewritten plan that swaps fields,
		changes a default, or drops a sanitize method or a page fails here, at
		the source. The entry point comes from wordpress-hx.json, never from
		the plan.
	**/
	public static function checkSettings(context:ProjectContext, plan:PluginPlan):Void {
		final session = PluginCompilationRegistry.server(context.bootstrap.root);
		final root = compileRoot(session, "settings");
		final planOutput = Path.join(root, "checked-plugin-plan.json");
		try {
			final sourceRoot = Path.join(root, "source");
			PluginMacroRuntime.syncProjectApi(sourceRoot);
			final plannedSettings = Path.join(root, "planned-settings.txt");
			CompileServerSession.writeIfChanged(plannedSettings, Buffer.from(PluginPlanCodec.settingsText(plan.settingsPages), "utf8"));
			final arguments = ["-cp", sourceRoot];
			final sourceRoots = [
				for (root in context.bootstrap.sourceRoots)
					Path.resolve(context.bootstrap.root, root).split("\\").join("/")
			];
			for (root in sourceRoots) {
				arguments.push("-cp");
				arguments.push(root);
			}
			for (define in [
				"wordpress-hx-project-id=" + plan.slug,
				"wordpress-hx-profile=" + plan.profile,
				"wordpress-hx-source-roots=" + sourceRoots.join(","),
				"wordpress-hx-plan-output=" + planOutput,
				"wordpress-hx-entry-point=" + PluginMacroRuntime.entryPoint(context),
				"wordpress-hx-planned-settings=" + plannedSettings,
				"wordpress-hx-planned-admin-checks=" + PluginPlanRules.adminChecks(plan.adminPages, plan.postTypes)
			]) {
				arguments.push("-D");
				arguments.push(define);
			}
			// First of the init macros, as in the typing compile: no other one may load a project module before.
			arguments.push("--macro");
			arguments.push("wordpresshx.WordPress.retypeProjectSources()");
			for (argument in CompilerRunner.serverArguments(context)) {
				arguments.push(argument);
			}
			arguments.push("--macro");
			arguments.push("wordpresshx.WordPress.checkPlannedPlugin()");
			arguments.push(PluginMacroRuntime.entryPoint(context));
			arguments.push("--no-output");
			final workingDirectory = emptyWorkingDirectory(context, root);
			final result = CompilerRunner.compileHaxe(session, "settings", arguments, workingDirectory, 120000, planOutput,
				() -> CompileServerSession.removePath(planOutput));
			if (result.error != null) {
				invalid("could not start the exact Haxe compiler for the plugin plan check");
			}
			if (result.status != 0) {
				compileFailure(context, result, workingDirectory, root, "the plugin plan check failed");
			}
			releaseRoot(session, root, [planOutput]);
		} catch (failure:haxe.Exception) {
			releaseRoot(session, root, [planOutput]);
			throw failure;
		} catch (failure:Error) {
			releaseRoot(session, root, [planOutput]);
			throw failure;
		}
	}

	/**
		Every loader with the objects its adapter passes: a block's
		attributes object (an instance of the block's attributes class), when
		the loader takes it, then its context object if requested, then its settings objects. An admin action's
		function takes its form object the same way.
	**/
	static function plannedLoaders(plan:PluginPlan):Array<{loader:PluginLoader, parameters:Array<PluginSettingsParameter>}> {
		final result:Array<{loader:PluginLoader, parameters:Array<PluginSettingsParameter>}> = [];
		for (block in plan.blocks) {
			final render = block.render;
			final loader = render == null ? null : render.loader;
			if (loader != null) {
				final attributesName = loader.attributesName;
				final parameters:Array<PluginSettingsParameter> = attributesName == null ? [] : [{name: attributesName, className: block.attributes}];
				if (loader.contextName != null) {
					parameters.push({name: loader.contextName, className: block.context.className});
				}
				result.push({loader: loader, parameters: parameters.concat(loader.settings)});
			}
		}
		for (page in plan.settingsPages) {
			final loader = page.introLoader;
			if (loader != null) {
				result.push({loader: loader, parameters: loader.settings});
			}
		}
		for (page in plan.adminPages) {
			final loader = page.loader;
			if (loader != null) {
				result.push({loader: loader, parameters: loader.settings});
			}
			for (action in page.actions) {
				final formName = action.handler.attributesName;
				final form:Array<PluginSettingsParameter> = formName == null ? [] : [{name: formName, className: action.form}];
				result.push({loader: action.handler, parameters: form.concat(action.handler.settings)});
			}
		}
		return result;
	}

	/**
		`<class>.<method>(<name>:<type>,...)`, then `:<result type>` for a
		hook or sanitize callback: the plan's view of one method that
		WordPress.checkPrivateCallbacks verifies.
	**/
	static function plannedEntry(callback:PrivateEntryMethod):String {
		final result = callback.result;
		return callback.className + "." + callback.methodName + "(" + [
			for (parameter in callback.parameters)
				parameter.name + ":" + switch parameter.type {
					case HookString: "String";
					case HookInt: "Int";
					case HookBool: "Bool";
					case HookWpPost: "WP_Post";
					case HookVoid | HookMarkup: invalid("a private callback parameter cannot be Void or ServerMarkup");
				}
		].concat([for (setting in callback.settings) setting.name + ":" + setting.className]).join(",") + ")" + (result == null ? "" : ":" + switch result {
			case HookString: "String";
			case HookInt: "Int";
			case HookBool: "Bool";
			case HookVoid: "Void";
			case HookWpPost: invalid("a private callback cannot return a WP_Post");
			case HookMarkup: invalid("a private callback cannot return ServerMarkup; only the markup package does");
		});
	}

	/** A typed argument that keeps the callback reachable; Entry is never executed. */
	static function placeholder(type:PluginHookValue):String {
		return switch type {
			case HookString: '""';
			case HookInt: "0";
			case HookBool: "false";
			case HookWpPost: "null";
			case HookVoid: invalid("hook callback parameters cannot be Void");
			case HookMarkup: invalid("hook callback parameters cannot be ServerMarkup");
		};
	}

	/**
		An empty working directory for the stock compile, holding only a copy
		of the project's `.haxerc`, so that a Lix `haxe` shim picks the same
		Haxe version as in the project root. `.haxerc` is not a Haxe module.
		In a session's directory it stays from one compile to the next.
	**/
	static function emptyWorkingDirectory(context:ProjectContext, root:String):String {
		final directory = Path.join(root, "work");
		CompileServerSession.ensureDirectory(directory);
		final haxerc = Path.join(context.bootstrap.root, ".haxerc");
		final copy = Path.join(directory, ".haxerc");
		if (Fs.existsSync(haxerc) && Fs.lstatSync(haxerc).isFile()) {
			CompileServerSession.writeIfChanged(copy, Fs.readFileSync(haxerc));
		} else {
			CompileServerSession.removePath(copy);
		}
		return directory;
	}

	static function assertNoEntryShadow(context:ProjectContext):Void {
		for (root in context.bootstrap.sourceRoots) {
			for (path in [ENTRY_PATH, POSTS_PATH]) {
				final relative = root + "/" + path;
				if (Fs.existsSync(Path.resolve(context.bootstrap.root, relative))) {
					invalid("project source collides with the compiler-owned private entry: " + relative);
				}
			}
		}
	}

	static function requireDirectory(path:String, label:String):Void {
		if (!Fs.existsSync(path)) {
			invalid(label + " is missing");
		}
		final stats = Fs.lstatSync(path);
		if (stats.isSymbolicLink() || !stats.isDirectory()) {
			invalid(label + " is not a regular directory");
		}
	}

	static function removeTemporary(root:String):Void {
		final expectedPrefix = Path.join(Os.tmpdir(), TEMPORARY_PREFIX);
		if (!StringTools.startsWith(root, expectedPrefix) || !Fs.existsSync(root)) {
			return;
		}
		removeTree(root);
	}

	static function removeTree(path:String):Void {
		final stats = Fs.lstatSync(path);
		if (stats.isSymbolicLink() || stats.isFile()) {
			Fs.unlinkSync(path);
			return;
		}
		if (!stats.isDirectory()) {
			invalid("private compiler directory changed to a special file");
		}
		final names = Fs.readdirSync(path);
		names.sort(compareText);
		for (name in names) {
			removeTree(Path.join(path, name));
		}
		Fs.rmdirSync(path);
	}

	static function countKeys<T>(values:Map<String, T>):Int {
		var count = 0;
		for (_ in values.keys()) {
			count++;
		}
		return count;
	}

	static function requiredMapValue(values:Map<String, String>, key:String):String {
		final value = values.get(key);
		if (value == null) {
			return invalid("private class map lost a compiler-produced entry");
		}
		return value;
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : left > right ? 1 : 0;
	}

	static function invalid<T>(message:String, ?compilerErrors:Array<HaxeError>, ?paths:MachinePaths):T {
		final crash = CompilerOutput.crashFix(message);
		throw new CliFailure("WPHX5200", message, 5, "private-php-emission", null, crash != null ? [crash] : [
			"Keep each hook callback and route handler a public static Haxe method with the documented types, then rebuild.",
			"If the bounded stock closure changed, migrate the behavior to the native compiler instead of weakening isolation."
		], null, compilerErrors, paths);
	}

	/** A failed private compile, with the positions of its errors (CompilerOutput). */
	static function compileFailure<T>(context:ProjectContext, result:ChildProcessSpawnSyncResult, workingDirectory:String, root:String, fallback:String):T {
		final paths = CompilerOutput.paths(context, [
			CompilerOutput.root(Path.join(root, "source"), "<wphx-api>", SourceOrigin.Generated)
		]);
		final redacted = CompilerOutput.transcript(context, StringTools.trim(Std.string(result.stdout) + Std.string(result.stderr)));
		return invalid(redacted.length == 0 ? fallback : redacted, CompilerOutput.errors(paths, Std.string(result.stderr), workingDirectory), paths);
	}
}
