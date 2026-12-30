package wordpresshx.cli.project;

import haxe.Resource;
import js.node.Buffer;
import js.node.Fs;
import js.node.Os;
import js.node.Path;
import wordpresshx.cli.CliFailure;
import wordpresshx.plan.PluginPlan;

/** Materialize the packaged compile-time API only for one bounded invocation. */
class PluginMacroRuntime {
	/**
		Each module of the compile-time API is packaged as the resource
		`wordpresshx-project-api/<path below a class path root>`
		(profiles/wphx.hxml).
	**/
	static inline final RESOURCE_PREFIX = "wordpresshx-project-api/";

	/** The package that the compile-time API owns; no project module may live in it. */
	public static inline final API_PACKAGE = "wordpresshx";

	/** The modules that only `wphx test` compiles, packaged as those of the API but apart, so that builds do not write them. */
	static inline final TEST_RESOURCE_PREFIX = "wordpresshx-test-api/";

	/** The editor compile's main, packaged outside the API prefix so that only that compile writes it. */
	static inline final EDITOR_ENTRY_RESOURCE_ID = "wordpresshx-editor-entry";

	public static inline final EDITOR_ENTRY_CLASS = "wordpresshx.EditorEntry";

	static inline final EDITOR_ENTRY_MODULE = "wordpresshx/EditorEntry.hx";

	/** The start of its temporary directories' names (PrivateTemporaryDirectory). */
	public static inline final TEMPORARY_PREFIX = "wordpresshx-plugin-plan-";

	/**
		The UTF-8 bytes of each packaged module this process has read, by
		resource name. A resource is part of the running wphx and never
		changes while it runs, but decoding one (Base64, then UTF-8) is slow:
		`wphx dev` writes the whole compile-time API before each of the three
		compile-server requests of a build, which cost about 80 ms of every
		save before the decoded bytes were kept.
	**/
	static final packagedBytes:Map<String, Buffer> = [];

	/** The packaged module names of the compile-time API, read once (see `apiModules`). */
	static var packagedModules:Null<Array<String>> = null;

	public static function prepare(context:ProjectContext):PluginMacroInvocation {
		return materialize(context, false, context.bootstrap.sourceRoots.copy(), context.bootstrap.testRoots.copy());
	}

	/**
		The invocation of a typing compile through the compile server: the API
		and the plan at the fixed paths of the server's session, so that the
		server reuses its cache (CompileServerSession). Only the plan, which
		the compile writes again, is removed when the compile ends.
	**/
	public static function prepareServer(context:ProjectContext, session:CompileServerSession):PluginMacroInvocation {
		assertNoProjectShadow(context);
		final root = session.directory("typing");
		final sourceRoot = Path.join(root, "source");
		syncProjectApi(sourceRoot);
		final planPath = Path.join(root, "plugin-plan.json");
		CompileServerSession.removePath(planPath);
		return {
			temporaryRoot: null,
			sourceRoot: sourceRoot,
			planPath: planPath,
			projectId: PluginPlanReader.configuredProjectId(context),
			profileId: context.profileId(),
			sourceRoots: context.bootstrap.sourceRoots.copy(),
			testRoots: context.bootstrap.testRoots.copy(),
			assetRoots: context.bootstrap.assetRoots.copy(),
			entryPoint: entryPoint(context)
		};
	}

	/**
		The typing compile as the project's editor configuration
		(IdeConfiguration) gives it to a Haxe language server: the API below
		`apiRoot` and the plan at `planPath`, both relative to the project
		root, where the language server runs Haxe. The editor's diagnostics
		request is a full compile, which writes the plan; the file is wphx's.
	**/
	public static function prepareIde(context:ProjectContext, apiRoot:String, planPath:String):PluginMacroInvocation {
		assertNoProjectShadow(context);
		syncIdeApi(Path.join(context.bootstrap.root, apiRoot));
		return {
			temporaryRoot: null,
			sourceRoot: apiRoot,
			planPath: planPath,
			projectId: PluginPlanReader.configuredProjectId(context),
			profileId: context.profileId(),
			sourceRoots: context.bootstrap.sourceRoots.copy(),
			testRoots: context.bootstrap.testRoots.copy(),
			assetRoots: context.bootstrap.assetRoots.copy(),
			entryPoint: entryPoint(context)
		};
	}

	/**
		The invocation of `wphx test`. It adds the test runner, the entry point
		of that compile, and counts the test roots as source roots, so that test
		code keeps the markup package boundary of source code. The shadow check
		already refuses a project module at `wordpresshx/TestRunner.hx`.
	**/
	public static function prepareTests(context:ProjectContext):PluginMacroInvocation {
		return materialize(context, true, context.bootstrap.sourceRoots.concat(context.bootstrap.testRoots), []);
	}

	static function materialize(context:ProjectContext, withTestRunner:Bool, sourceRoots:Array<String>, testRoots:Array<String>):PluginMacroInvocation {
		assertNoProjectShadow(context);
		final temporaryRoot = PrivateTemporaryDirectory.create(TEMPORARY_PREFIX);
		final sourceRoot = Path.join(temporaryRoot, "source");
		writeProjectApi(sourceRoot);
		if (withTestRunner) {
			for (name in Resource.listNames()) {
				if (StringTools.startsWith(name, TEST_RESOURCE_PREFIX)) {
					final path = Path.join(sourceRoot, name.substr(TEST_RESOURCE_PREFIX.length));
					Fs.writeFileSync(path, packaged(name, "packaged Haxe test runner resource is missing"), {flag: "wx", mode: 0x1a4});
				}
			}
		}
		return {
			temporaryRoot: temporaryRoot,
			sourceRoot: sourceRoot,
			planPath: Path.join(temporaryRoot, "plugin-plan.json"),
			projectId: PluginPlanReader.configuredProjectId(context),
			profileId: context.profileId(),
			sourceRoots: sourceRoots,
			testRoots: testRoots,
			assetRoots: context.bootstrap.assetRoots.copy(),
			entryPoint: entryPoint(context)
		};
	}

	/** The compile-time API and the editor compile's main (`EDITOR_ENTRY_CLASS`) below a new class path root. */
	public static function writeEditorApi(root:String):Void {
		writeProjectApi(root);
		Fs.writeFileSync(Path.join(root, EDITOR_ENTRY_MODULE), editorEntrySource(), {flag: "wx", mode: 0x1a4});
	}

	/**
		The compile-time API and the editor compile's main below a class path
		root that may already hold them, rewriting only a file whose bytes
		differ, so that a compile server keeps the typed modules of the others.
	**/
	public static function syncEditorApi(root:String):Void {
		syncProjectApi(root);
		CompileServerSession.writeIfChanged(Path.join(root, EDITOR_ENTRY_MODULE), editorEntrySource());
	}

	/**
		The compile-time API and the editor compile's main below the editor
		configuration's class path root, as `syncEditorApi` writes them, less
		any other file there, such as a module that an earlier wphx wrote and
		this one no longer has.
	**/
	static function syncIdeApi(root:String):Void {
		syncEditorApi(root);
		final kept = apiModules().concat([EDITOR_ENTRY_MODULE]);
		for (file in filesBelow(root, "")) {
			if (kept.indexOf(file) < 0) {
				Fs.unlinkSync(Path.join(root, file));
			}
		}
	}

	/** The files and links below `directory`, as `/`-separated paths that start with `prefix`, in name order. */
	static function filesBelow(directory:String, prefix:String):Array<String> {
		final names = Fs.readdirSync(directory);
		names.sort(compareText);
		var found:Array<String> = [];
		for (name in names) {
			final path = Path.join(directory, name);
			final stats = Fs.lstatSync(path);
			if (!stats.isSymbolicLink() && stats.isDirectory()) {
				found = found.concat(filesBelow(path, prefix + name + "/"));
			} else {
				found.push(prefix + name);
			}
		}
		return found;
	}

	static function editorEntrySource():Buffer {
		return packaged(EDITOR_ENTRY_RESOURCE_ID, "packaged Haxe editor entry resource is missing");
	}

	/** Write every module of the compile-time API below a new class path root. */
	public static function writeProjectApi(root:String):Void {
		for (module in apiModules()) {
			final path = Path.join(root, module);
			ensureDirectory(Path.dirname(path));
			Fs.writeFileSync(path, projectApiSource(module), {flag: "wx", mode: 0x1a4});
		}
	}

	/**
		Write every module of the compile-time API below a class path root that
		may already hold it, rewriting only a file whose bytes differ, so that
		a compile server keeps the typed modules of the others.
	**/
	public static function syncProjectApi(root:String):Void {
		for (module in apiModules()) {
			CompileServerSession.writeIfChanged(Path.join(root, module), projectApiSource(module));
		}
	}

	/** The packaged modules of the compile-time API, as paths below a class path root, in name order. */
	static function apiModules():Array<String> {
		final known = packagedModules;
		if (known != null) {
			return known.copy();
		}
		final modules = [
			for (name in Resource.listNames())
				if (StringTools.startsWith(name, RESOURCE_PREFIX)) name.substr(RESOURCE_PREFIX.length)
		];
		modules.sort(compareText);
		if (modules.indexOf(API_PACKAGE + "/WordPress.hx") < 0) {
			throw new CliFailure("WPHX3300", "packaged Haxe project API resource is missing", 70, "haxe-typing-and-plan");
		}
		packagedModules = modules;
		return modules.copy();
	}

	static function projectApiSource(module:String):Buffer {
		return packaged(RESOURCE_PREFIX + module, "packaged Haxe project API resource is missing: " + module);
	}

	/**
		The UTF-8 bytes of the packaged text resource `name`, decoded on first
		use and kept for the rest of the process (`packagedBytes`). Callers
		write the bytes and never change them.
	**/
	static function packaged(name:String, missing:String):Buffer {
		final known = packagedBytes.get(name);
		if (known != null) {
			return known;
		}
		final source = Resource.getString(name);
		if (source == null || source.length == 0) {
			throw new CliFailure("WPHX3300", missing, 70, "haxe-typing-and-plan");
		}
		final bytes = Buffer.from(source, "utf8");
		packagedBytes.set(name, bytes);
		return bytes;
	}

	public static function compilerArguments(invocation:PluginMacroInvocation):Array<String> {
		final testRoots = invocation.testRoots.length == 0 ? [] : ["-D", "wordpress-hx-test-roots=" + invocation.testRoots.join(",")];
		return [
			"-cp",
			invocation.sourceRoot,
			"-D",
			"wordpress-hx-project-id=" + invocation.projectId,
			"-D",
			"wordpress-hx-profile=" + invocation.profileId,
			"-D",
			"wordpress-hx-source-roots=" + invocation.sourceRoots.join(","),
			"-D",
			"wordpress-hx-plan-output=" + invocation.planPath,
			"-D",
			"wordpress-hx-entry-point=" + invocation.entryPoint,
			"-D",
			"wordpress-hx-asset-roots=" + invocation.assetRoots.join(","),
			"--macro",
			"wordpresshx.WordPress.retypeProjectSources()",
			"--macro",
			"wordpresshx.WordPress.requireNullSafety()"
		].concat(testRoots);
	}

	/** The configured entry point class, which ProjectLoader checked is a Haxe type with a module in a source root. */
	public static function entryPoint(context:ProjectContext):String {
		return ProjectContract.string(context.bootstrap.config, "entryPoint", "project configuration");
	}

	public static function finish(invocation:PluginMacroInvocation, context:ProjectContext):Null<PluginPlan> {
		var plan:Null<PluginPlan> = null;
		if (Fs.existsSync(invocation.planPath)) {
			final stats = Fs.lstatSync(invocation.planPath);
			if (stats.isSymbolicLink() || !stats.isFile()) {
				discard(invocation);
				throw new CliFailure("WPHX3301", "plugin or theme compiler plan is not a regular private file", 5, "haxe-typing-and-plan");
			}
			final source = Fs.readFileSync(invocation.planPath).toString("utf8");
			if (ThemePlanReader.isTheme(source)) {
				// A theme's plan: the build reads it from the registry, beside the plugin plan it is not.
				PluginCompilationRegistry.putTheme(context.bootstrap.root, ThemePlanReader.decode(source, context));
			} else {
				plan = PluginPlanReader.decode(source, context);
			}
		}
		discard(invocation);
		return plan;
	}

	public static function discard(invocation:PluginMacroInvocation):Void {
		final temporaryRoot = invocation.temporaryRoot;
		if (temporaryRoot == null) {
			CompileServerSession.removePath(invocation.planPath);
			return;
		}
		final expectedPrefix = Path.join(Os.tmpdir(), TEMPORARY_PREFIX);
		if (!StringTools.startsWith(temporaryRoot, expectedPrefix) || !Fs.existsSync(temporaryRoot)) {
			return;
		}
		removeTree(temporaryRoot);
	}

	/**
		Refuse a project module in the SDK-owned package below any directory
		that a compile of this project searches: each source and test root, and
		the project root itself. The typing compile runs in the project root,
		and Haxe searches its working directory as a class path too, so
		`<project>/wordpresshx/api/_php/Std.hx` would shadow as well as a file
		below `src/`.
	**/
	static function assertNoProjectShadow(context:ProjectContext):Void {
		for (root in context.bootstrap.sourceRoots.concat(context.bootstrap.testRoots).concat(["."])) {
			final relative = root == "." ? API_PACKAGE : root + "/" + API_PACKAGE;
			final shadow = firstModule(Path.resolve(context.bootstrap.root, relative), relative);
			if (shadow != null) {
				throw new CliFailure("WPHX3302", "project source may not shadow the packaged WordPressHx compile-time API", 5, "haxe-typing-and-plan", shadow,
					[
						"Move the module out of the wordpresshx package, which the SDK owns; import wordpresshx.WordPress from the exact SDK instead."
					]);
			}
		}
	}

	/**
		The first Haxe module or link below a directory of the SDK-owned
		package, or null. Every module there can shadow the API: Haxe resolves an
		unqualified type name in the API module's own package before the
		standard library, so a project `wordpresshx/plan/Std.hx` would replace
		`Std` inside the plan modules.
	**/
	static function firstModule(directory:String, relative:String):Null<String> {
		if (!Fs.existsSync(directory) || !Fs.lstatSync(directory).isDirectory()) {
			return null;
		}
		final names = Fs.readdirSync(directory);
		names.sort(compareText);
		for (name in names) {
			final stats = Fs.lstatSync(Path.join(directory, name));
			// A case-insensitive file system resolves `Std.hx` to `Std.HX` too.
			if (stats.isSymbolicLink() || (stats.isFile() && StringTools.endsWith(name.toLowerCase(), ".hx"))) {
				return relative + "/" + name;
			}
			if (stats.isDirectory()) {
				final nested = firstModule(Path.join(directory, name), relative + "/" + name);
				if (nested != null) {
					return nested;
				}
			}
		}
		return null;
	}

	static function ensureDirectory(path:String):Void {
		if (Fs.existsSync(path)) {
			return;
		}
		final parent = Path.dirname(path);
		if (parent != path) {
			ensureDirectory(parent);
		}
		Fs.mkdirSync(path, 0x1c0);
	}

	static function removeTree(path:String):Void {
		final stats = Fs.lstatSync(path);
		if (stats.isSymbolicLink() || stats.isFile()) {
			Fs.unlinkSync(path);
			return;
		}
		if (!stats.isDirectory()) {
			throw new CliFailure("WPHX3303", "private compiler directory changed to a special file", 70, "haxe-typing-and-plan");
		}
		final names = Fs.readdirSync(path);
		names.sort(compareText);
		for (name in names) {
			removeTree(Path.join(path, name));
		}
		Fs.rmdirSync(path);
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : left > right ? 1 : 0;
	}
}
