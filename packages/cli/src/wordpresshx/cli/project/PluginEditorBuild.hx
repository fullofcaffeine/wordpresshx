package wordpresshx.cli.project;

import haxe.DynamicAccess;
import haxe.Exception;
import js.lib.Error;
import js.node.ChildProcess;
import js.node.ChildProcess.ChildProcessSpawnSyncOptions;
import js.node.ChildProcess.ChildProcessSpawnSyncResult;
import js.node.Buffer;
import js.node.Fs;
import js.node.Os;
import js.node.Path;
import wordpress.hx.compiler.php.profile.WordPressRestArgument;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.MachinePaths;
import wordpresshx.cli.NodeGlobals;
import wordpresshx.cli.SourceMapData;
import wordpresshx.cli.closedjson.JsonParser;
import wordpresshx.cli.closedjson.JsonReader;
import wordpresshx.cli.closedjson.JsonValue;
import wordpresshx.cli.project.LastEditorBundles.EditorBundle;
import wordpresshx.cli.project.LastEditorBundles.EditorChunk;
import wordpresshx.cli.project.PluginBlockRender.PluginBlockAttribute;
import wordpresshx.cli.project.PluginBlockRender.PluginBlockValue;
import wordpresshx.cli.project.PluginRestClient.PluginRestClientFile;
import wordpresshx.cli.project.ProjectPackages.PackageEntry;
import wordpresshx.cli.setup.InstalledTools;
import wordpresshx.plan.PluginPlan;
import wordpresshx.cli.SourcePosition.SourceOrigin;

/**
	One block of the plugin plan, with the `block.json` the editor compile
	wrote for it. A dynamic block also has its render function, with the
	attributes record's fields in declaration order and the defaults that
	`block.json` gives them.
**/
typedef PluginEditorBlock = {
	final name:String;
	final slug:String;
	final metadata:String;
	final render:Null<PluginBlockRender>;

	/** The block's stylesheet in the project, by its path from the project root, which the plugin publishes as `blocks/<slug>/style.css`; null when it has none. */
	final style:Null<String>;
}

/**
	The editor compiles after Genes typed them: strict TSX in a private
	directory for each script, and the plan's blocks.
**/
typedef PluginEditorCompilation = {
	/**
		The compiles' private directory: a new temporary directory, or, for a
		compile through the compile server, the `editor` directory of its
		session, which keeps the same paths from build to build.
	**/
	final root:String;

	/**
		The session whose directory `root` is, which keeps the last bundles;
		null for a compile without a server, whose `root` `discard` removes.
	**/
	final session:Null<CompileServerSession>;

	/** The entry point's source file, for diagnostics. */
	final entryPath:Null<String>;

	final blocks:Array<PluginEditorBlock>;

	/** Whether the plugin has a block script (it declares blocks) and an editor extensions script (it declares `editor` entries). */
	final blockScript:Bool;

	final extensionsScript:Bool;

	/** The front-end output files in webpack entry order, shared runtime first when present. */
	final views:Array<PluginEditorScript>;

	/** For each script's directory, the maps that lead from its TSX files to the Haxe code (EditorSourceMap). */
	final maps:Map<String, Map<String, SourceMapData>>;
}

/** The editor files a build publishes, the source maps beside them, the licenses of the packages in its scripts, and which scripts it did not bundle again (LastEditorBundles). */
typedef PluginEditorFiles = {
	final files:Array<PluginEmittedFile>;
	final sourceMaps:Array<PluginRestClientFile>;
	final licenses:Array<String>;
	final reused:Array<String>;
}

/** One of the plugin's editor scripts: the compile's directory below the private root, the TSX entry, and the published files. */
typedef PluginEditorScript = {
	final directory:String;

	/** The TSX entry's name without `.tsx`; `@wordpress/scripts` names its output after it. */
	final entry:String;

	final script:String;
	final asset:String;
}

/**
	The browser half of a plugin build. Genes compiles the
	packaged `wordpresshx.EditorEntry` with the project's sources once for
	each:

	- the block script, `editor/editor.js`, registers the editor views of
	  every block that `WordPress.plugin` declares in the entry point, and
	  the Gutenberg block builder writes each block's `block.json`, which
	  names the script;
	- the editor extensions script, `editor/extensions.js`
	  (`-D wordpress-hx-editor-extensions`), runs the `editor` entries
	  (sidebars, stores, onLoad functions), and the plugin's PHP enqueues it
	  in the block editor (PluginEditorScriptAdapter).
	- the view compile builds the public scripts for blocks with a
	  viewScript. Separate entries share one webpack runtime.

	WordPress 7.0 loads every block's editor script in the widgets editors
	too, where `wp-editor` must not load (wp_check_widget_editor_deps in
	wp-includes/widgets.php), and a sidebar needs `wp-editor`; so the two
	are separate, and the block script may not depend on `wp-editor`. The
	official `@wordpress/scripts` build bundles each with its dependency file.
	All compiles see the markup package as stubs (`WordPress.stubPackage`),
	and both type every module of the project's source roots again
	(`WordPress.retypeProjectSources`), which changes nothing without a
	compile server and makes a compile on one write what a compile without
	one writes (packages/cli/scripts/test-warm-editor.py). Both refuse a value
	that can be null as the typing compile does (`WordPress.requireNullSafety`).
**/
class PluginEditorBuild {
	/** The start of its temporary directories' names (PrivateTemporaryDirectory). */
	public static inline final TEMPORARY_PREFIX = "wordpresshx-editor-";

	static inline final SDK_DIRECTORY = "browser-sdk";

	/** The fix for a wphx that lacks a file of its own package. */
	public static inline final INSTALL_AGAIN = "Install @wordpress-hx/cli again. In a checkout of the repository, run npm --prefix packages/cli run build there.";

	/** The fix for a computer without Lix. */
	public static inline final INSTALL_LIX = "Run npm install --global lix@15.12.4, then `wphx setup`.";

	/** The fix for installed npm packages of the bundler that lack a file. */
	static inline final REPAIR = "Delete that folder and run `wphx setup` again. In a checkout of the repository, run bash packages/gutenberg/scripts/install-build-tooling.sh there.";

	/** The exact profile's browser HXX data in the SDK: the base catalog and the catalogs layered on it. */
	static inline final PROFILE_DIRECTORY = "packages/gutenberg/src/wordpress/hx/gutenberg/profile";

	static inline final BASE_CATALOG = "wp70-release.browser-hxx.json";
	static final CATALOG_FILE = ~/^wp70-release\.([a-z][a-z0-9]*(?:-[a-z0-9]+)*)\.browser-hxx\.json$/;

	/** The plugin's block script, from the plugin root; each `block.json` names it as `file:../../editor/editor.js`. */
	public static inline final EDITOR_SCRIPT = "editor/editor.js";

	public static inline final EDITOR_ASSET = "editor/editor.asset.php";

	/** The plugin's editor extensions script, which PluginEditorScriptAdapter enqueues in the block editor. */
	public static inline final EXTENSIONS_SCRIPT = "editor/extensions.js";

	public static inline final EXTENSIONS_ASSET = "editor/extensions.asset.php";

	/**
		A single view keeps its original script and handle. With several views
		the block directory slugs, checked unique by PluginPlanReader, name
		the entries. The same inventory drives packaging and dev verification.
	**/
	public static function viewScripts(plan:PluginPlan):Array<PluginEditorScript> {
		final names = [
			for (block in plan.blocks)
				if (block.viewScript != null) "block-" + block.name.split("/")[1]
		];
		return switch names.length {
			case 0: [];
			case 1: [VIEW];
			case _: [for (name in ["shared"].concat(names)) viewPart(name)];
		};
	}

	static function viewPart(name:String):PluginEditorScript {
		return {
			directory: "view",
			entry: name,
			script: "view/" + name + ".js",
			asset: "view/" + name + ".asset.php"
		};
	}

	/** The routes' client, which `wordpress.hx.gutenberg.rest.RouteCalls` imports; Genes writes that folder only for a script that calls a route. */
	static inline final REST_MODULE = "wordpress/hx/gutenberg/rest/rest-client.js";

	/** A block's stylesheet, beside its `block.json`, which names it as `file:./style.css`. */
	public static inline final BLOCK_STYLE = "style.css";

	static final BLOCK_SCRIPT:PluginEditorScript = {
		directory: "blocks",
		entry: "editor",
		script: EDITOR_SCRIPT,
		asset: EDITOR_ASSET
	};
	static final EXTENSIONS:PluginEditorScript = {
		directory: "extensions",
		entry: "extensions",
		script: EXTENSIONS_SCRIPT,
		asset: EXTENSIONS_ASSET
	};
	static final VIEW:PluginEditorScript = viewPart("view");

	/**
		Script handles of the block editor itself, which a view script may not
		depend on: it runs on the public pages, where loading an editor
		package means loading the editor's code and styles for every visitor.
		The view script's compile keeps only the members it calls, so a view
		script function beside an edit view does not bring the edit view's
		packages; one that uses an editor package itself does.
	**/
	static final VIEW_REFUSED = [
		"wp-block-editor",
		"wp-blocks",
		"wp-components",
		"wp-core-data",
		"wp-editor",
		"wp-plugins",
		"wp-server-side-render"
	];

	/**
		Script handles that WordPress 7.0 refuses beside the widgets editors
		(wp_check_widget_editor_deps), where it also loads every block's
		editor script.
	**/
	static final WIDGETS_EDITOR_REFUSED = ["wp-editor"];

	/** Where the bundler writes the list of the files it read and loaded, for LastEditorBundles; unset, it writes none. */
	static inline final INPUT_LIST_VARIABLE = "WPHX_BUNDLE_INPUTS";

	/** The project whose npm packages the bundler may use, and where it writes its report on them, for ProjectPackages. */
	static inline final PROJECT_VARIABLE = "WPHX_PROJECT_ROOT";

	static inline final PACKAGE_REPORT_VARIABLE = "WPHX_PACKAGE_REPORT";

	static final INTEGER = ~/^(?:0|-?[1-9][0-9]*)$/;
	static final ERROR_LINE = ~/^([^:\s][^:]*\.hx):[0-9]+: (?:characters|lines) [0-9]+-[0-9]+ : /;
	static final MODULE_FILE = ~/(\.[a-z0-9]+)?\.hx$/;
	static final ASSET = ~/^<\?php return array\('dependencies' => array\(((?:'[a-z0-9-]+'(?:, '[a-z0-9-]+')*)?)\), 'version' => '([0-9a-f]{20})'\);\n$/;
	static final PUBLISHED_ASSET = ~/^<\?php return array\('dependencies' => array\(((?:'[a-z0-9-]+'(?:, '[a-z0-9-]+')*)?)\), 'version' => '([0-9a-f]{20})', 'handle' => '(wphx-[a-z0-9]+(?:-[a-z0-9]+)*-(?:editor|view(?:--(?:shared|block-[a-z][a-z0-9-]*))?))'\);\n$/;

	/** Files `@wordpress/scripts` writes for one entry; the plugin gets the script and its `.asset.php`, and EditorSourceMap reads the map. */
	static function bundleFiles(entry:String):Array<String> {
		return [entry + ".asset.php", entry + ".js", entry + ".js.map"];
	}

	/** `<entry package>.editor`, the browser package of the block views. */
	public static function editorPackage(context:ProjectContext):String {
		final parts = PluginMacroRuntime.entryPoint(context).split(".");
		parts.pop();
		return parts.concat(["editor"]).join(".");
	}

	/** The project-relative Haxe files below the editor package, in each source root, in name order. */
	public static function editorModules(context:ProjectContext):Array<String> {
		final relative = editorPackage(context).split(".").join("/");
		final found:Array<String> = [];
		for (root in context.bootstrap.sourceRoots) {
			collectModules(context, root + "/" + relative, found);
		}
		return found;
	}

	static function collectModules(context:ProjectContext, directory:String, found:Array<String>):Void {
		final absolute = Path.resolve(context.bootstrap.root, directory);
		if (!Fs.existsSync(absolute) || !Fs.lstatSync(absolute).isDirectory()) {
			return;
		}
		final names = Fs.readdirSync(absolute);
		names.sort((left, right) -> left < right ? -1 : left > right ? 1 : 0);
		for (name in names) {
			final stats = Fs.lstatSync(Path.join(absolute, name));
			if (stats.isDirectory()) {
				collectModules(context, directory + "/" + name, found);
			} else if (stats.isFile() && StringTools.endsWith(name, ".hx") && name != "import.hx") {
				found.push(directory + "/" + name);
			}
		}
	}

	/**
		Type the plan's blocks and its editor entries with Genes, in one compile
		for each script the plan needs. Haxe errors fail as WPHX2002 with
		project-relative positions.

		With a compile server session (`wphx dev`), each compile is a request
		to the session's server for that script (RequestServers), sent through
		the Lix shim with `--connect`: the shim resolves `-lib` from the SDK's `haxe_libraries` exactly as a direct
		compile does. Every path that a request names on the class path or in
		a define comes from the session's `editor` directory, so the server
		keeps its cache for these compiles between builds (Haxe keeps one cache
		for each set of defines, beside the typing compile's). The one define
		whose value follows the project, the render functions without
		`BlockContent`, changes only when that set of blocks or their render
		functions changes; that build's block script compile then starts a
		new cache.
		The project's modules are typed again in every request
		(`WordPress.retypeProjectSources`), so either cache sees every view. The compiles run
		directly, as without a session, when the server does not run behind
		the Lix shim (a request through the shim carries `--haxe-version`,
		which only the shim's server reads), or when the SDK's `.haxerc` names
		another Haxe version than the project lock, which the server runs.
	**/
	public static function compile(context:ProjectContext, plan:PluginPlan, session:Null<CompileServerSession>):PluginEditorCompilation {
		final sdk = sdkRoot();
		final haxe = haxeShim();
		final entryPoint = PluginMacroRuntime.entryPoint(context);
		final entry = entryPath(context, entryPoint);
		final server = session != null
			&& session.lixServer
			&& LixHaxeBinary.configuredVersion(Path.join(sdk, "packages/gutenberg")) == LixHaxeBinary.lockedVersion(context) ? session : null;
		// Genes refuses an output path below a symbolic link, such as macOS's /var/folders.
		final root = server == null ? PrivateTemporaryDirectory.create(TEMPORARY_PREFIX,
			Fs.realpathSync(Os.tmpdir())) : Fs.realpathSync(server.directory("editor"));
		final removable = server == null;
		try {
			final apiRoot = Path.join(root, "api");
			if (server == null) {
				PluginMacroRuntime.writeEditorApi(apiRoot);
			} else {
				// Rewritten only when its bytes change, so the server keeps the typed API.
				PluginMacroRuntime.syncEditorApi(apiRoot);
			}
			var blocks:Array<PluginEditorBlock> = [];
			final maps:Map<String, Map<String, SourceMapData>> = [];
			final views = viewScripts(plan);
			final split = views.length > 1 ? ["-D", "wordpress-hx-split-views"] : [];
			if (plan.blocks.length > 0) {
				final scriptRoot = Path.join(root, BLOCK_SCRIPT.directory);
				final metadataRoot = Path.join(scriptRoot, "metadata");
				final planPath = Path.join(scriptRoot, "static-block-plan.json");
				maps.set(BLOCK_SCRIPT.directory, compilePart(context, plan, sdk, haxe, server, root, apiRoot, BLOCK_SCRIPT, entry, [
					"-D",
					"wordpress_hx_block_editor_script=" + EDITOR_SCRIPT,
					"-D",
					"wordpress_hx_static_block_plan=" + planPath,
					"-D",
					"wordpress_hx_static_block_output=" + metadataRoot
				].concat(renderWithoutContent(plan)).concat(split)));
				blocks = readBlocks(planPath, metadataRoot, plan, entry, views.length > 1);
			}
			if (plan.editor.length > 0) {
				final scriptRoot = Path.join(root, EXTENSIONS.directory);
				final editorPlanPath = Path.join(scriptRoot, "editor-plan.txt");
				maps.set(EXTENSIONS.directory, compilePart(context, plan, sdk, haxe, server, root, apiRoot, EXTENSIONS, entry, [
					"-D",
					"wordpress-hx-editor-extensions",
					"-D",
					"wordpress-hx-editor-plan=" + editorPlanPath
				]));
				checkEditorEntries(editorPlanPath, plan, entry);
			}
			if (views.length > 0) {
				final scriptRoot = Path.join(root, VIEW.directory);
				final viewPlanPath = Path.join(scriptRoot, "view-plan.txt");
				maps.set(VIEW.directory, compilePart(context, plan, sdk, haxe, server, root, apiRoot, VIEW, entry, [
					"-D",
					"wordpress-hx-block-views",
					"-D",
					"wordpress-hx-editor-plan=" + viewPlanPath
				].concat(split)));
				checkViewScripts(viewPlanPath, plan, entry);
			}
			return {
				root: root,
				session: server,
				entryPath: entry,
				blocks: blocks,
				blockScript: plan.blocks.length > 0,
				extensionsScript: plan.editor.length > 0,
				views: views,
				maps: maps
			};
		} catch (failure:Exception) {
			if (removable) {
				removeTree(root);
			}
			throw failure;
		} catch (failure:Error) {
			if (removable) {
				removeTree(root);
			}
			throw failure;
		}
	}

	/**
		The dynamic blocks whose render function takes no `BlockContent`, as
		`-D wordpress_hx_render_without_block_content=name:pack.Class.method,...`,
		or nothing when there is none. The editor compile sees the markup
		package's functions without their types, so only the plan tells it;
		it refuses an edit view of such a block that shows inner blocks, which
		the page would never show (WPX6140).
	**/
	static function renderWithoutContent(plan:PluginPlan):Array<String> {
		final entries = [
			for (block in plan.blocks) {
				final render = block.render;
				if (render != null && render.contentName == null) block.name + ":" + render.className + "." + render.methodName;
			}
		];
		return entries.length == 0 ? [] : ["-D", "wordpress_hx_render_without_block_content=" + entries.join(",")];
	}

	/**
		One script's directory below the compiles' private directory, empty: a
		session's directory still holds the previous build's TSX, plans and
		bundle, and the block builder refuses a plan or `block.json` that
		already exists.
	**/
	static function newScriptRoot(root:String, part:PluginEditorScript):Void {
		final scriptRoot = Path.join(root, part.directory);
		CompileServerSession.removePath(scriptRoot);
		Fs.mkdirSync(scriptRoot, 0x1c0);
		Fs.mkdirSync(Path.join(scriptRoot, "metadata"), 0x1c0);
		Fs.mkdirSync(Path.join(scriptRoot, "tsx"), 0x1c0);
	}

	/**
		The SDK's part of the editor compile: the Gutenberg HXX profile, with
		its Haxe libraries, the build package, and the browser HXX catalogs.
		The paths are relative to `<sdk>/packages/gutenberg`, where the
		compile runs, and the Lix shim resolves the libraries there.
	**/
	static function sdkArguments(sdk:String):Array<String> {
		return [
			"profiles/hxx-common.hxml",
			"-cp",
			"../build/src",
			"-D",
			"wordpress_hx_browser_hxx_catalog=" + catalogIds(sdk).join(",")
		];
	}

	/**
		The project's part of the editor compile, the same for both scripts:
		the compile-time API and the editor entry below `apiRoot`, the source
		roots, and what `WordPress.plugin` reads in this compile.
	**/
	static function laneArguments(context:ProjectContext, apiRoot:String, projectRoot:String, sourceRoots:Array<String>):Array<String> {
		final arguments = ["-cp", apiRoot];
		for (sourceRoot in sourceRoots) {
			arguments.push("-cp");
			arguments.push(sourceRoot);
		}
		return arguments.concat([
			"-main",
			PluginMacroRuntime.EDITOR_ENTRY_CLASS,
			// WordPress.plugin reads only its blocks, or only its editor entries, in this compile.
			"-D",
			"wordpress-hx-editor",
			"-D",
			// The plan's slug, which PluginPlanReader requires to be the configured project ID.
			"wordpress-hx-project-id=" + PluginPlanReader.configuredProjectId(context),
			"-D",
			"wordpress-hx-entry-point=" + PluginMacroRuntime.entryPoint(context),
			"-D",
			"wordpress-hx-source-roots=" + sourceRoots.join(","),
			"-D",
			"wordpress-hx-project-root=" + projectRoot,
			"-D",
			"wordpress-hx-asset-roots=" + context.bootstrap.assetRoots.join(","),
			// The markup package is server code: this compile sees it as stubs.
			"--macro",
			"wordpresshx.WordPress.stubPackage('" + PluginMarkupCompiler.packageName(context) + "')",
			// On a compile server, the project's modules are typed again, so their macros run in every request.
			"--macro",
			"wordpresshx.WordPress.retypeProjectSources()",
			// The typing compile sees the editor package as stubs, and no `#if js` code, so both are checked here.
			"--macro",
			"wordpresshx.WordPress.requireNullSafety()",
			"--macro",
			"wordpresshx._internal.TypeScriptFiles.check()"
		]);
	}

	/**
		The editor compile as the project's editor configuration
		(IdeConfiguration) gives it to a Haxe language server, which runs Haxe
		in the project root: the block script's compile without its plan,
		metadata and script defines, which only name what the compile writes,
		and with `--no-output`. The SDK's libraries are resolved here, so the
		language server needs no Lix scope of the SDK. `apiRoot` and `output`
		are relative to the project root.
	**/
	public static function ideArguments(context:ProjectContext, apiRoot:String, output:String):Array<String> {
		final sdk = sdkRoot();
		return IdeConfiguration.resolveLibraries(haxeShim(), Path.join(sdk, "packages/gutenberg"), sdkArguments(sdk))
			.concat(laneArguments(context, apiRoot, ".", context.bootstrap.sourceRoots))
			.concat(["--no-output", "-js", output]);
	}

	/** One Genes compile of the editor entry for one script, with that script's defines; it returns the maps of the TSX files. */
	static function compilePart(context:ProjectContext, plan:PluginPlan, sdk:String, haxe:String, session:Null<CompileServerSession>, root:String,
			apiRoot:String, part:PluginEditorScript, entry:Null<String>, defines:Array<String>):Map<String, SourceMapData> {
		final tsxRoot = Path.join(root, part.directory, "tsx");
		final tsxEntry = Path.join(tsxRoot, part.entry + ".tsx");
		final routes = Path.join(root, "editor-routes.txt");
		CompileServerSession.writeIfChanged(routes, Buffer.from(PluginRestClient.handlers(plan), "utf8"));
		final sourceRoots = [
			for (root in context.bootstrap.sourceRoots)
				Path.resolve(context.bootstrap.root, root)
		];
		// `dump-path` is where Haxe writes its notes when it crashes; without it, that is the SDK's folder.
		final arguments = sdkArguments(sdk).concat(laneArguments(context, apiRoot, context.bootstrap.root, sourceRoots))
			.concat(defines)
			.concat(["-D", "dump-path=" + Path.join(root,
				"dump")]) // Genes names the project's files in its maps by their path from the map, and others by their class path.
			.concat(["-D", "js-source-map", "-D", "genes.source_map_root=" + context.bootstrap.root])
			.concat(["-D", "wordpress-hx-editor-routes=" + routes, "-js", tsxEntry]);
		final options:ChildProcessSpawnSyncOptions = {
			cwd: Path.join(sdk, "packages/gutenberg"),
			encoding: "utf8",
			timeout: 300000,
			stdio: ["ignore", "pipe", "pipe"]
		};
		final clean = () -> newScriptRoot(root, part);
		if (session == null) {
			clean();
		}
		final result:ChildProcessSpawnSyncResult = session == null ? ChildProcess.spawnSync(haxe, arguments,
			options) : session.requests.run(part.directory, haxe, haxe, arguments, options, tsxEntry, clean);
		if (result.error != null) {
			throw new CliFailure("WPHX2001", "could not start the Lix Haxe shim for the editor compile", 6, "haxe-typing-and-plan", entry, [
				"Install the exact Lix package and run lix download in the browser SDK's packages/gutenberg directory."
			]);
		}
		CompileInterrupted.check(result, "the editor compile", "haxe-typing-and-plan");
		if (result.status != 0) {
			final errors = [
				for (line in (Std.string(result.stderr) + "\n" + Std.string(result.stdout)).split("\n"))
					if (StringTools.trim(line).length > 0 && line.indexOf(" : Warning : ") < 0) line
			];
			final paths = editorPaths(context, sdk, root);
			final transcript = CompilerOutput.transcript(context, errors.join("\n"));
			final hints = serverModuleHints(context, entry, transcript);
			// The hints name project files relative to the project root; CompilerOutput finds them there.
			final positioned = CompilerOutput.errors(paths, hints.concat([Std.string(result.stderr)]).join("\n"), Path.join(sdk, "packages/gutenberg"));
			throw new CliFailure("WPHX2002", transcript.length == 0 ? "editor compile typing failed" : hints.concat([transcript]).join("\n"), 5,
				"haxe-typing-and-plan", entry, CompilerOutput.fixes(transcript), null, positioned, paths);
		}
		// The script's directory was emptied before the compile, so the entry exists only if this compile wrote it.
		if (!Fs.existsSync(tsxEntry)) {
			throw new CliFailure("WPHX2002", "the editor compile wrote no " + part.entry + ".tsx", 5, "haxe-typing-and-plan", entry, ["Rerun the command."]);
		}
		final maps = EditorSourceMap.take(tsxRoot);
		final restModule = Path.join(tsxRoot, REST_MODULE);
		if (Fs.existsSync(Path.dirname(restModule))) {
			if (part == VIEW) {
				refuseViewCalls(context, sdk, root, tsxRoot, entry);
			}
			Fs.writeFileSync(restModule, PluginRestClient.editorModule(plan));
		}
		return maps;
	}

	/**
		Fail at each `Rest.use` and `Rest.call` that the view script reaches.
		In that compile RestCallMacros writes the call's place where the
		route's name goes, and Haxe has removed the calls of code that only
		the editor uses.
	**/
	static function refuseViewCalls(context:ProjectContext, sdk:String, root:String, tsxRoot:String, entry:Null<String>):Void {
		final lines:Array<String> = [];
		searchViewCalls(tsxRoot, lines);
		if (lines.length == 0) {
			// The view script only names a type of the package, such as `RestError`.
			return;
		}
		final paths = editorPaths(context, sdk, root);
		final text = lines.join("\n");
		throw new CliFailure("WPHX3504", CompilerOutput.transcript(context, text), 5, "haxe-typing-and-plan", entry, [
			"Call the plugin's routes from the editor's views only; give the front end its data in the block's render function."
		], null,
			CompilerOutput.errors(paths, text, Path.join(sdk, "packages/gutenberg")), paths);
	}

	static function searchViewCalls(directory:String, lines:Array<String>):Void {
		final names = Fs.readdirSync(directory);
		names.sort((left, right) -> left < right ? -1 : left > right ? 1 : 0);
		for (name in names) {
			final path = Path.join(directory, name);
			if (Fs.lstatSync(path).isDirectory()) {
				searchViewCalls(path, lines);
				continue;
			}
			for (part in Fs.readFileSync(path, "utf8").split("\"wphx-view-call ").slice(1)) {
				lines.push(part.substr(0, part.indexOf("\""))
					+ " : this `Rest` call is in the view script, which runs on the public pages, but `Rest.use` and `Rest.call` are for the editor");
			}
		}
	}

	/**
		One line, positioned at the import in the entry point, for each server
		module that the editor compile failed to type. The editor compile types
		the entry point for the browser, so every project module that the
		entry point imports by name is typed as JavaScript too, and code that
		needs a system platform or PHP fails there even though the server
		compiles accept it. The editor package and the entry point itself are
		not server modules, and the markup package is stubs; their errors need
		no explanation.
	**/
	static function serverModuleHints(context:ProjectContext, entry:Null<String>, transcript:String):Array<String> {
		final entryPoint = PluginMacroRuntime.entryPoint(context);
		final editor = editorPackage(context);
		final markup = PluginMarkupCompiler.packageName(context);
		final entrySource = entry == null ? "" : Fs.readFileSync(Path.resolve(context.bootstrap.root, entry)).toString("utf8");
		final hints:Array<String> = [];
		final seen = new Map<String, Bool>();
		for (line in transcript.split("\n")) {
			// A value that can be null is an error in browser code too, not a sign of code for the server.
			if (!ERROR_LINE.match(line) || line.indexOf(CompilerOutput.NULL_SAFETY) >= 0) {
				continue;
			}
			final file = ERROR_LINE.matched(1);
			var module:Null<String> = null;
			for (root in context.bootstrap.sourceRoots) {
				if (StringTools.startsWith(file, root + "/")) {
					module = MODULE_FILE.replace(file.substr(root.length + 1), "").split("/").join(".");
				}
			}
			if (module == null
				|| seen.exists(module)
				|| module == entryPoint
				|| StringTools.startsWith(module, editor + ".")
				|| StringTools.startsWith(module, markup + ".")) {
				continue;
			}
			seen.set(module, true);
			// `import M;`, `import M as N;`, `import M.Sub;`, `using M;`, or the package's `import p.*;`.
			final dot = module.lastIndexOf(".");
			final wildcard = dot < 0 ? "" : "|" + module.substr(0, dot).split(".").join("\\.") + "\\.\\*";
			final importLine = new EReg("^([ \t]*(?:import|using)[ \t]+)(" + module.split(".").join("\\.") + "(?:\\.[A-Za-z_][A-Za-z0-9_]*)?" + wildcard
				+ ")([ \t]+(?:as|in)[ \t]+[A-Za-z_][A-Za-z0-9_]*)?[ \t]*;",
				"m");
			final reason = " is server code that the editor compile types as JavaScript, because it types the entry point "
				+ entryPoint
				+ " for the browser; guard its platform-only code (such as Sys, sys.io, or php) with #if php or #if sys";
			if (entry != null && importLine.match(entrySource)) {
				final before = importLine.matchedLeft();
				final lineNumber = before.split("\n").length;
				final column = before.length - (before.lastIndexOf("\n") + 1) + importLine.matched(1).length + 1;
				hints.push(entry
					+ ":"
					+ lineNumber
					+ ": characters "
					+ column
					+ "-"
					+ (column + importLine.matched(2).length)
					+ " : "
					+ module
					+ reason
					+ ", or import it from code that only the server compiles type");
			} else {
				hints.push((entry == null ? "<entry point>" : entry) + ":1: characters 1-1 : " + module + reason
					+ "; the entry point imports code that uses it");
			}
		}
		return hints;
	}

	/**
		Bundle each script's TSX with the official WordPress build and return
		the files the plugin publishes.

		The block script comes with each block's `block.json`, and its
		dependency file also names its handle, `wphx-<slug>-editor`: WordPress
		7.0 registers a `block.json` script under the handle its asset file
		names and registers it once (register_block_script_handle in
		wp-includes/blocks.php), so every block of the plugin shares it and
		the editor loads it once. The prefix keeps it apart from core handles
		such as `code-editor`. The block script may not depend on a handle
		that WordPress refuses beside the widgets editors, where it loads it
		too. The editor extensions script's dependency file is published as
		`@wordpress/scripts` wrote it; the plugin's PHP names its handle.
	**/
	public static function bundle(context:ProjectContext, compilation:PluginEditorCompilation):PluginEditorFiles {
		final sdk = sdkRoot();
		final admitted = admittedHandles(sdk);
		final reused:Array<String> = [];
		final files:Array<PluginEmittedFile> = [];
		final npm = new ProjectPackages(context);
		final packages:Array<PackageEntry> = [];
		final sourceMaps:Array<PluginRestClientFile> = [];
		final bundleScript = (part:PluginEditorScript) -> {
			final outputs = part == VIEW ? compilation.views : [part];
			final built = bundlePart(context, compilation, npm, sdk, part, reused, outputs);
			for (output in outputs) {
				final chunk = built.chunks.get(output.entry);
				validateAsset(chunk.asset, admitted, built.packages);
				sourceMaps.push(sourceMap(context, compilation, output, chunk));
			}
			for (entry in built.packages) {
				packages.push(entry);
			}
			return built;
		};
		if (compilation.blockScript) {
			final bundle = bundleScript(BLOCK_SCRIPT);
			final built = bundle.chunks.get(BLOCK_SCRIPT.entry);
			for (handle in assetHandles(built.asset)) {
				if (WIDGETS_EDITOR_REFUSED.indexOf(handle) >= 0) {
					throw new CliFailure("WPHX3504",
						"the block editor script depends on script handle "
						+ handle
						+ ProjectPackages.importersOf(bundle.packages, handle)
						+ ", but block editor scripts also load in the widgets editor, where "
						+ handle
						+ " is not allowed; move this to an editor entry",
						5, "asset-build", compilation.entryPath, [
							"Use the editor component, such as PluginSidebar, from a view of Editor.sidebar or an Editor.onLoad function in WordPress.plugin({editor: [...]}), not from a block's views."
						]);
				}
			}
			final published = publishedAsset(built.asset, scriptHandle(context));
			validatePublishedAsset(published, admitted, scriptHandle(context));
			for (block in compilation.blocks) {
				files.push(new PluginEmittedFile(BlockAsset, "block-metadata", "blocks/" + block.slug + "/block.json", block.metadata));
				final style = block.style;
				if (style != null) {
					files.push(new PluginEmittedFile(BlockAsset, "block-style", "blocks/" + block.slug + "/" + BLOCK_STYLE, stylesheet(context, style)));
				}
			}
			files.push(new PluginEmittedFile(BlockAsset, "block-editor-script", EDITOR_SCRIPT, built.script));
			files.push(new PluginEmittedFile(BlockAsset, "block-editor-asset", EDITOR_ASSET, published));
		}
		if (compilation.extensionsScript) {
			final built = bundleScript(EXTENSIONS).chunks.get(EXTENSIONS.entry);
			files.push(new PluginEmittedFile(BlockAsset, "editor-extensions-script", EXTENSIONS_SCRIPT, built.script));
			files.push(new PluginEmittedFile(BlockAsset, "editor-extensions-asset", EXTENSIONS_ASSET, built.asset));
		}
		if (compilation.views.length > 0) {
			final bundle = bundleScript(VIEW);
			final translateShared = sharedTranslations(bundle);
			for (part in compilation.views) {
				final built = bundle.chunks.get(part.entry);
				for (handle in assetHandles(built.asset)) {
					if (VIEW_REFUSED.indexOf(handle) >= 0) {
						throw new CliFailure("WPHX3504",
							"the view script depends on script handle "
							+ handle
							+ ProjectPackages.importersOf(bundle.packages, handle)
							+ ", which is part of the block editor, but the view script runs on the public pages",
							5, "asset-build", compilation.entryPath, [
								"Use only the browser's DOM and the packages the front end needs in a viewScript function and the code it calls; keep block editor components and APIs in the edit and save views."
							]);
					}
				}
				final handle = viewHandle(context, part);
				final published = publishedAsset(built.asset, handle, translateShared && part.entry == "shared");
				validatePublishedAsset(published, admitted, handle);
				files.push(new PluginEmittedFile(BlockAsset, "block-view-script", part.script, built.script));
				files.push(new PluginEmittedFile(BlockAsset, "block-view-asset", part.asset, published));
			}
		}
		return {
			files: files,
			sourceMaps: sourceMaps,
			licenses: npm.notices(packages, InstalledTools.bundler(sdk)),
			reused: reused
		};
	}

	/** A double hyphen separates the plugin slug from a chunk name so two plugins cannot claim the same handle. */
	static function viewHandle(context:ProjectContext, part:PluginEditorScript):String {
		final suffix = part == VIEW ? "" : "--" + part.entry;
		return "wphx-" + PluginPlanReader.configuredProjectId(context) + "-view" + suffix;
	}

	/**
		The text of a block's stylesheet, which the plan reader checked is a
		regular `.css` file of an asset root; it must be UTF-8, as WordPress
		serves it.
	**/
	static function stylesheet(context:ProjectContext, path:String):String {
		final bytes = Fs.readFileSync(Path.resolve(context.bootstrap.root, path));
		final text = bytes.toString("utf8");
		if (Buffer.compareBuffers(bytes, Buffer.from(text, "utf8")) != 0) {
			throw new CliFailure("WPHX3508", "block stylesheet " + path + " is not UTF-8 text", 5, "asset-build", path, ["Save the stylesheet as UTF-8."]);
		}
		return text;
	}

	/**
		One script's `@wordpress/scripts` build: the bundle and its dependency
		file. In a compile server session, the last bundle when everything it
		was made of is as it was (LastEditorBundles); its script is then added
		to `reused`.
	**/
	static function bundlePart(context:ProjectContext, compilation:PluginEditorCompilation, npm:ProjectPackages, sdk:String, part:PluginEditorScript,
			reused:Array<String>, outputs:Array<PluginEditorScript>):EditorBundle {
		final tooling = InstalledTools.bundler(sdk);
		final wpScripts = Path.join(tooling, "node_modules/@wordpress/scripts/bin/wp-scripts.js");
		if (!Fs.existsSync(wpScripts)) {
			throw missingSdk("the installed bundler of WordPress is not complete: " + tooling, REPAIR);
		}
		final tsxRoot = Path.join(compilation.root, part.directory, "tsx");
		final bundleRoot = Path.join(compilation.root, part.directory, "bundle");
		Fs.writeFileSync(Path.join(tsxRoot, "package.json"), Fs.readFileSync(Path.join(tooling, "package.json")));
		final typeScript = ProjectTypeScript.copy(context, tsxRoot);
		final linked = npm.link(tooling, tsxRoot);
		final paths = editorPaths(context, sdk, compilation.root);
		final packageReport = Path.join(compilation.root, part.directory, "npm-packages.json");
		final environment = bundlerEnvironment(Path.join(compilation.root, part.directory), tsxRoot);
		environment.set(PROJECT_VARIABLE, context.bootstrap.root);
		environment.set(PACKAGE_REPORT_VARIABLE, packageReport);
		// The ordered names pair the checked plan with the generated BlockView modules.
		final entries = [for (output in outputs) output.entry];
		final split = outputs.length > 1 ? [PluginPlanReader.configuredProjectId(context)].concat(entries.slice(1)).join(",") : null;
		if (split != null) {
			environment.set("WPHX_BLOCK_VIEWS", split);
		}
		final session = compilation.session;
		final inputList = Path.join(compilation.root, part.directory, "bundle-inputs.json");
		var key:Null<String> = null;
		if (session != null) {
			key = LastEditorBundles.key(tsxRoot, tooling);
			if (key != null && split != null) {
				key += ":" + split;
			}
			final last = session.bundles.find(part.directory, key);
			if (last != null) {
				npm.check(last.packages, compilation.entryPath, paths);
				for (output in outputs) {
					reused.push(output.script);
				}
				return last;
			}
			environment.set(INPUT_LIST_VARIABLE, inputList);
		}
		if (typeScript || linked) {
			final sources = split == null ? [part.entry + ".tsx"] : [for (i in 0...(outputs.length - 1)) "wordpresshx/BlockView" + i + ".tsx"];
			ProjectTypeScript.check(context, npm, tooling, tsxRoot, sources, compilation.entryPath, paths);
		}
		Fs.symlinkSync(Path.join(tooling, "node_modules"), Path.join(tsxRoot, "node_modules"), "dir");
		final startedAt = Date.now().getTime();
		final result:ChildProcessSpawnSyncResult = ChildProcess.spawnSync(NodeGlobals.process().execPath, [
			wpScripts,
			"build",
			part.entry + ".tsx",
			"--config",
			Path.join(InstalledTools.bundlerSource(sdk), "webpack.config.cjs"),
			"--output-path",
			bundleRoot
		], {
			cwd: tsxRoot,
			env: environment,
			encoding: "utf8",
			timeout: 600000,
			stdio: ["ignore", "pipe", "pipe"]
		});
		CompileInterrupted.check(result, "WordPress's bundler", "asset-build");
		final packages = ProjectPackages.read(packageReport);
		npm.check(packages, compilation.entryPath, paths);
		if (result.error != null || result.status != 0) {
			final output = StringTools.trim(Std.string(result.stdout) + "\n" + Std.string(result.stderr));
			final transcript = CompilerOutput.transcript(context, output);
			throw new CliFailure("WPHX3503", "the official WordPress editor bundle failed: " + transcript, 5, "asset-build", compilation.entryPath,
				["Rerun wphx build; report the transcript if the generated TSX does not bundle."], null, null, paths);
		}
		validateBundleInventory(bundleRoot, entries, compilation.entryPath);
		final chunks:Map<String, EditorChunk> = [];
		for (output in outputs) {
			final name = output.entry;
			final asset = readText(Path.join(bundleRoot, name + ".asset.php"), name + " asset file", "asset-build");
			chunks.set(name, {
				script: readText(Path.join(bundleRoot, name + ".js"), name + " bundle", "asset-build"),
				map: readText(Path.join(bundleRoot, name + ".js.map"), name + " source map", "asset-build"),
				asset: split == null ? asset : withoutHandle(asset, viewHandle(context, output))
			});
		}
		final bundle:EditorBundle = {chunks: chunks, packages: packages};
		if (session != null) {
			session.bundles.keep(part.directory, key, bundle, inputList, startedAt);
		}
		return bundle;
	}

	/** The map from a bundled script to the Haxe code, which the build publishes beside the ZIP. */
	static function sourceMap(context:ProjectContext, compilation:PluginEditorCompilation, part:PluginEditorScript, built:EditorChunk):PluginRestClientFile {
		return {
			path: part.script + ".map",
			bytes: Buffer.from(EditorSourceMap.join(context, PluginPlanReader.configuredProjectId(context), part.script, assetVersion(built.asset), built.map,
				compilation.maps.get(part.directory) ?? new Map(), Path.join(compilation.root, part.directory, "tsx")),
				"utf8")
		};
	}

	/** The version that `@wordpress/scripts` gave the script: a digest of its bytes, which WordPress puts into its address. */
	static function assetVersion(asset:String):String {
		if (!ASSET.match(asset)) {
			throw new CliFailure("WPHX3504", "editor.asset.php differs from the dependency file format of @wordpress/scripts 31.5.0", 5, "asset-build");
		}
		return ASSET.matched(2);
	}

	/** The editor script's handle: `wphx-` and the plugin slug, then `-editor`. */
	public static function scriptHandle(context:ProjectContext):String {
		return "wphx-" + PluginPlanReader.configuredProjectId(context) + "-editor";
	}

	/**
		WordPress looks up translations by the script's own path. Webpack can
		put the text in shared.js but leaves the window external for wp-i18n
		in each entry. Treat translations as shared once two entries use them,
		the same threshold as the shared chunk. Keep the entries' own catalogs.
	**/
	static function sharedTranslations(bundle:EditorBundle):Bool {
		if (!bundle.chunks.exists("shared")) {
			return false;
		}
		var translated = 0;
		for (chunk in bundle.chunks) {
			if (assetHandles(chunk.asset).contains("wp-i18n")) {
				translated++;
			}
		}
		return translated >= 2;
	}

	/** Publish only validated dependencies, the original content version and the planned handle. */
	static function publishedAsset(asset:String, handle:String, translate:Bool = false):String {
		final dependencies = assetHandles(asset);
		if (translate && !dependencies.contains("wp-i18n")) {
			dependencies.push("wp-i18n");
		}
		return "<?php return array('dependencies' => array("
			+ [for (dependency in dependencies) "'" + dependency + "'"].join(", ")
				+ "), 'version' => '"
				+ assetVersion(asset)
				+ "', 'handle' => '"
				+ handle
				+ "');\n";
	}

	/** The published dependency file: the format above, with the plugin's handle and only admitted dependencies. */
	static function validatePublishedAsset(source:String, admitted:Array<String>, handle:String):Void {
		validateAsset(withoutHandle(source, handle), admitted, []);
	}

	/** With a shared runtime, WordPress already writes the handle. Verify it before applying the usual dependency and version checks. */
	static function withoutHandle(source:String, handle:String):String {
		if (!PUBLISHED_ASSET.match(source) || PUBLISHED_ASSET.matched(3) != handle) {
			throw new CliFailure("WPHX3504", "the published editor.asset.php is not the dependency file with the handle " + handle, 5, "asset-build");
		}
		return "<?php return array('dependencies' => array("
			+ PUBLISHED_ASSET.matched(1)
			+ "), 'version' => '"
			+ PUBLISHED_ASSET.matched(2)
			+ "');\n";
	}

	/**
		The bundler's whole environment. ADR-016 forbids undeclared environment
		from changing emitted bytes, and browserslist, Babel, and
		@wordpress/scripts all read variables (BROWSERSLIST, BABEL_ENV,
		NODE_ENV, WP_*). Only PATH (to find the Node that runs webpack) and
		TMPDIR pass through. browserslist stops its upward config search at the
		TSX root, and Babel caches inside the private build directory.
	**/
	static function bundlerEnvironment(temporaryRoot:String, tsxRoot:String):DynamicAccess<String> {
		final inherited = NodeGlobals.process().env;
		final environment = new DynamicAccess<String>();
		final nodeDirectory = Path.dirname(NodeGlobals.process().execPath);
		final path = inherited.get("PATH");
		environment.set("PATH", path == null || path.length == 0 ? nodeDirectory : nodeDirectory + Path.delimiter + path);
		final temporary = inherited.get("TMPDIR");
		if (temporary != null && temporary.length > 0) {
			environment.set("TMPDIR", temporary);
		}
		environment.set("NODE_ENV", "production");
		environment.set("BROWSERSLIST_ROOT_PATH", tsxRoot);
		environment.set("BABEL_CACHE_DIRECTORY", Path.join(temporaryRoot, "babel-cache"));
		return environment;
	}

	/** A file the build would not publish, such as a split chunk or editor CSS, must not be dropped silently. */
	static function validateBundleInventory(bundleRoot:String, scripts:Array<String>, entry:Null<String>):Void {
		final names = Fs.existsSync(bundleRoot) ? Fs.readdirSync(bundleRoot) : [];
		names.sort((left, right) -> left < right ? -1 : left > right ? 1 : 0);
		final expected = [for (script in scripts) for (file in bundleFiles(script)) file];
		final unexpected = [
			for (name in names)
				if (name != "externalized-dependencies.json" && expected.indexOf(name) < 0) name
		];
		final missing = [for (name in expected) if (names.indexOf(name) < 0) name];
		if (unexpected.length > 0 || missing.length > 0) {
			throw new CliFailure("WPHX3505",
				"the editor bundle must contain the planned scripts ("
				+ scripts.join(", ")
				+ "), their assets and maps. "
				+ (unexpected.length > 0 ? "It also produced " + unexpected.join(", ") : "It is missing " + missing.join(", ")),
				5, "asset-build", entry, [
					"Remove the dynamic import or stylesheet import from the editor views. Only planned scripts and their assets are published."
				]);
		}
	}

	public static function discard(compilation:PluginEditorCompilation):Void {
		if (compilation.session == null) {
			removeTree(compilation.root);
		}
	}

	static function entryPath(context:ProjectContext, className:String):Null<String> {
		final relative = className.split(".").join("/") + ".hx";
		for (root in context.bootstrap.sourceRoots) {
			final candidate = root + "/" + relative;
			final absolute = Path.resolve(context.bootstrap.root, candidate);
			if (Fs.existsSync(absolute) && Fs.lstatSync(absolute).isFile()) {
				return candidate;
			}
		}
		return null;
	}

	/**
		The blocks of the plan with the `block.json` the editor compile wrote
		for each. The two compiles read the same `blocks` list of the entry
		point, so their blocks agree unless a plan was rewritten or a project
		macro changed one compile: the names, the order, the kind, and the
		attributes class must be the same, and a dynamic block's `block.json`
		attributes must be the fields of its attributes record, with the same
		types, because the render adapter fills every field of that record.
	**/
	static function readBlocks(planPath:String, metadataRoot:String, plan:PluginPlan, entry:Null<String>, split:Bool):Array<PluginEditorBlock> {
		final compiled:Array<{name:String, isDynamic:Bool, attributes:String}> = [];
		// The Gutenberg block builder writes its plan only when a block registers.
		if (Fs.existsSync(planPath))
			try {
				final document = JsonReader.from(JsonParser.parse(readText(planPath, "static block plan", "haxe-typing-and-plan")), "static block plan",
					"WPHX3501");
				for (value in document.array("blocks", "WPHX3501")) {
					final block = JsonReader.from(value, "static block", "WPHX3501");
					compiled.push({
						name: block.string("name", "WPHX3501"),
						isDynamic: block.string("kind", "WPHX3501") == "dynamic",
						attributes: block.string("attributesClass", "WPHX3501")
					});
				}
			} catch (failure:CliFailure) {
				throw failure;
			} catch (failure:Exception) {
				throw new CliFailure("WPHX3501", "the static block plan from the editor compile is invalid: " + failure.message, 5, "haxe-typing-and-plan",
					entry);
			}
		final planned = [
			for (block in plan.blocks)
				block.name + (block.render == null ? " static " : " dynamic ") + block.attributes
		];
		final typed = [
			for (block in compiled)
				block.name + (block.isDynamic ? " dynamic " : " static ") + block.attributes
		];
		if (planned.join("\n") != typed.join("\n")) {
			throw new CliFailure("WPHX3301",
				"the plugin plan records the blocks "
				+ planned.join(", ")
				+ ", but the editor compile registered "
				+ (typed.length == 0 ? "none" : typed.join(", ")),
				5, "haxe-typing-and-plan", entry, ["Rebuild; the plugin plan and the editor compile must come from the same build."]);
		}
		final blocks:Array<PluginEditorBlock> = [];
		for (block in plan.blocks) {
			final slug = block.name.substr(block.name.indexOf("/") + 1);
			final metadata = readText(Path.join(metadataRoot, "blocks", slug, "block.json"), "block.json for " + block.name, "haxe-typing-and-plan");
			validateMetadata(metadata, block, entry, split);
			final render = block.render;
			blocks.push({
				name: block.name,
				slug: slug,
				metadata: metadata,
				render: render == null ? null : blockRender(block, render, metadata, entry),
				style: block.style
			});
		}
		return blocks;
	}

	/**
		The `editor` entries the editor compile registered, in order, must be
		the plan's: the server compile enqueues the editor script on
		`enqueue_block_editor_assets` only for a plan with entries, so a
		project macro that changed the entries of one compile would leave them
		unloaded, or load a script that registers none.
	**/
	static function checkEditorEntries(path:String, plan:PluginPlan, entry:Null<String>):Void {
		final registered = Fs.existsSync(path) ? [
			for (line in readText(path, "editor plan", "haxe-typing-and-plan").split("\n"))
				if (line.length > 0) line
		] : [];
		final planned = [for (extension in plan.editor) extension.kind + " " + extension.name];
		if (planned.join("\n") != registered.join("\n")) {
			throw new CliFailure("WPHX3301",
				"the plugin plan records the editor entries "
				+ (planned.length == 0 ? "none" : planned.join(", "))
				+ ", but the editor compile registered "
				+ (registered.length == 0 ? "none" : registered.join(", ")),
				5, "haxe-typing-and-plan", entry, ["Rebuild; the plugin plan and the editor compile must come from the same build."]);
		}
	}

	/**
		The `viewScript` functions that the view script's compile calls, in
		order, must be the plan's, as `<block name> <function>` lines: each
		`block.json` that names the view script comes from the block script's
		compile, so a project macro that changed one compile would leave a
		block without its function or run one for another block.
	**/
	static function checkViewScripts(path:String, plan:PluginPlan, entry:Null<String>):Void {
		final registered = Fs.existsSync(path) ? [
			for (line in readText(path, "view script plan", "haxe-typing-and-plan").split("\n"))
				if (line.length > 0) line
		] : [];
		final planned = [
			for (block in plan.blocks)
				if (block.viewScript != null) block.name + " " + block.viewScript
		];
		if (planned.join("\n") != registered.join("\n")) {
			throw new CliFailure("WPHX3301",
				"the plugin plan records the view script functions "
				+ planned.join(", ")
				+ ", but the view script's compile calls "
				+ (registered.length == 0 ? "none" : registered.join(", ")),
				5, "haxe-typing-and-plan", entry, ["Rebuild; the plugin plan and the editor compile must come from the same build."]);
		}
	}

	/**
		A dynamic block's render function with its attributes record: each
		field of the plan's record in declaration order, with the type and
		default that `block.json` gives the attribute of that name. The render
		adapter checks each attribute against these types and uses these
		defaults for a missing one, so they must be exactly what WordPress
		reads.
	**/
	static function blockRender(block:PluginBlock, render:PluginRenderCall, metadata:String, entry:Null<String>):PluginBlockRender {
		final attributes = blockAttributes(metadata, block.name, entry);
		final fields:Array<PluginBlockAttribute> = [];
		for (field in block.fields) {
			final attribute = Lambda.find(attributes, candidate -> candidate.name == field.name);
			final type = attribute == null ? null : switch attribute.value {
				case BlockString(_) | BlockChoice(_, _): HookString;
				case BlockInt(_): HookInt;
				case BlockBool(_): HookBool;
			};
			if (attribute == null || type != field.type) {
				throw invalidRender(block.name,
					"the attributes record field "
					+ field.name
					+ ":"
					+ field.type
					+ " is not a block.json attribute of that type", entry);
			}
			fields.push(attribute);
		}
		if (fields.length != attributes.length) {
			throw invalidRender(block.name, "block.json has attributes that are not fields of the attributes record " + block.attributes, entry);
		}
		return {
			className: render.className,
			methodName: render.methodName,
			attributesName: render.attributesName,
			attributesClass: block.attributes,
			parameters: fields,
			context: render.contextName == null ? null : block.context,
			takesContent: render.contentName != null,
			settings: render.settings,
			loader: render.loader
		};
	}

	static function blockAttributes(metadata:String, name:String, entry:Null<String>):Array<PluginBlockAttribute> {
		final fields = switch JsonReader.from(JsonParser.parse(metadata), "block.json", "WPHX3501").value("attributes", "WPHX3501") {
			case ObjectValue(fields): fields;
			case _: throw invalidRender(name, "block.json attributes is not an object", entry);
		};
		final attributes:Array<PluginBlockAttribute> = [];
		for (field in fields) {
			final attribute = JsonReader.from(field.value, "block.json attribute " + field.name, "WPHX3501");
			final type = attribute.string("type", "WPHX3501");
			attribute.exact(["default", "type"].concat([for (key in ["enum", "role"]) if (attribute.has(key)) key]), "WPHX3501");
			final words = attribute.has("enum") ? attribute.strings("enum", "WPHX3501") : null;
			final value:PluginBlockValue = switch [type, attribute.value("default", "WPHX3501")] {
				case ["string", StringValue(text)] if (words == null): BlockString(text);
				case ["string", StringValue(text)] if (words.indexOf(text) >= 0): BlockChoice(text, words);
				case _ if (words != null): throw invalidRender(name, "attribute " + field.name + " has an enum without its default", entry);
				case ["boolean", BoolValue(flag)]: BlockBool(flag);
				case ["integer", NumberValue(source)] if (int32(source) != null): BlockInt(int32(source));
				case _: throw invalidRender(name, "attribute " + field.name + " is not a string, integer, or boolean with a default of its type", entry);
			};
			attributes.push({name: field.name, value: value});
		}
		return attributes;
	}

	/** The value of integer text within Haxe's 32-bit `Int` range, or null. */
	static function int32(source:String):Null<Int> {
		final value = INTEGER.match(source) ? Std.parseInt(source) : null;
		return value != null
			&& Std.string(value) == source
			&& value >= WordPressRestArgument.INT32_MINIMUM
			&& value <= WordPressRestArgument.INT32_MAXIMUM ? value : null;
	}

	static function invalidRender(name:String, reason:String, entry:Null<String>):CliFailure {
		return new CliFailure("WPHX3301", "the dynamic block " + name + " differs between the plugin plan and the editor compile: " + reason, 5,
			"haxe-typing-and-plan", entry, ["Rebuild; the plugin plan and the editor compile must come from the same build."]);
	}

	/**
		A block's `block.json` names the block and the plugin's editor script,
		and, exactly as the plan records them, the context values it uses
		(`usesContext`, the context class's fields in order), its stylesheet
		(`style`, `file:./style.css`) and the plugin's view script
		(`viewScript`), each absent when the block has none: WordPress gives
		the render adapter only the context values that `usesContext` lists.
	**/
	static function validateMetadata(source:String, block:PluginBlock, entry:Null<String>, split:Bool):Void {
		final name = block.name;
		try {
			final metadata = JsonReader.from(JsonParser.parse(source), "block.json", "WPHX3501");
			if (metadata.string("name", "WPHX3501") != name
				|| metadata.string("editorScript", "WPHX3501") != "file:../../" + EDITOR_SCRIPT) {
				throw new CliFailure("WPHX3501", "block.json for " + name + " does not name the block or the plugin's editor script " + EDITOR_SCRIPT, 5,
					"haxe-typing-and-plan", entry);
			}
			final context = block.context;
			final usesContext = metadata.has("usesContext") ? metadata.strings("usesContext", "WPHX3501") : [];
			final planned = context == null ? [] : [for (field in context.fields) field.key ?? field.name];
			final style = metadata.has("style") ? metadata.string("style", "WPHX3501") : null;
			final viewsMatch = if (block.viewScript == null || !metadata.has("viewScript")) {
				block.viewScript == null
				&& !metadata.has("viewScript");
			} else if (split) {
				final scripts = metadata.strings("viewScript", "WPHX3501");
				scripts.length == 2
				&& scripts[0] == "file:../../view/shared.js"
				&& scripts[1] == "file:../../view/block-" + name.split("/")[1] + ".js";
			} else {
				metadata.string("viewScript", "WPHX3501") == "file:../../" + VIEW.script;
			};
			if (usesContext.join("\n") != planned.join("\n")
				|| style != (block.style == null ? null : "file:./" + BLOCK_STYLE)
				|| !viewsMatch) {
				throw new CliFailure("WPHX3301",
					"the plugin plan and the editor compile's block.json differ in the context, stylesheet or view script of " + name, 5,
					"haxe-typing-and-plan", entry, ["Rebuild; the plugin plan and the editor compile must come from the same build."]);
			}
		} catch (failure:CliFailure) {
			throw failure;
		} catch (failure:Exception) {
			throw new CliFailure("WPHX3501", "block.json for " + name + " is invalid: " + failure.message, 5, "haxe-typing-and-plan", entry);
		}
	}

	/** The dependency handles of a dependency file in the exact `@wordpress/scripts` format. */
	static function assetHandles(source:String):Array<String> {
		if (!ASSET.match(source)) {
			throw new CliFailure("WPHX3504", "the editor asset file differs from the dependency file format of @wordpress/scripts 31.5.0", 5, "asset-build");
		}
		final list = ASSET.matched(1);
		return list.length == 0 ? [] : [for (quoted in list.split(", ")) quoted.substr(1, quoted.length - 2)];
	}

	/** Accept only the exact file `@wordpress/scripts` writes, with handles the exact profile admits. */
	static function validateAsset(source:String, admitted:Array<String>, packages:Array<PackageEntry>):Void {
		for (handle in assetHandles(source)) {
			if (admitted.indexOf(handle) < 0) {
				throw new CliFailure("WPHX3504",
					"the editor bundle depends on script handle "
					+ handle
					+ ProjectPackages.importersOf(packages, handle)
					+ ", which the wp70-release browser catalogs do not admit",
					5, "asset-build", null, ["Import only the WordPress packages the exact browser profile admits."]);
			}
		}
	}

	/**
		The ids of every browser HXX catalog that the exact profile layers on
		its base catalog, in name order: each `wp70-release.<id>.browser-hxx.json`
		of the SDK's profile directory. The editor compile selects all of them,
		so editor code may use every component the profile admits; the catalogs
		agree on each component they share (BrowserHxxProfile).
	**/
	static function catalogIds(sdk:String):Array<String> {
		final directory = Path.join(sdk, PROFILE_DIRECTORY);
		final names = Fs.existsSync(directory) ? Fs.readdirSync(directory) : [];
		names.sort((left, right) -> left < right ? -1 : left > right ? 1 : 0);
		final ids = [for (name in names) if (CATALOG_FILE.match(name)) CATALOG_FILE.matched(1)];
		if (ids.length == 0) {
			throw missingSdk("the browser SDK has no wp70-release browser HXX catalogs in " + PROFILE_DIRECTORY);
		}
		return ids;
	}

	/**
		The script handles an editor bundle may depend on: the base catalog's
		packages and its JSX runtime, React itself, and every handle that a catalog maps a
		WordPress package request to (its `mappings`). The mappings are
		written by hand; the profile checks only that each handle exists in
		WordPress 7.0. For wp70-release these are react, react-dom, react-jsx-runtime,
		wp-api-fetch, wp-block-editor, wp-blocks, wp-components, wp-core-data, wp-data,
		wp-editor, wp-element, wp-i18n, wp-plugins and wp-server-side-render, all
		registered by WordPress 7.0.
	**/
	static function admittedHandles(sdk:String):Array<String> {
		final handles:Array<String> = [];
		final admit = (handle:String) -> if (handles.indexOf(handle) < 0) handles.push(handle);
		for (catalog in [BASE_CATALOG].concat([for (id in catalogIds(sdk)) "wp70-release." + id + ".browser-hxx.json"])) {
			final path = Path.join(sdk, PROFILE_DIRECTORY, catalog);
			try {
				final document = JsonReader.from(JsonParser.parse(readText(path, "browser catalog", "asset-build")), catalog, "WPHX3500");
				if (catalog == BASE_CATALOG) {
					for (entry in document.array("packages", "WPHX3500")) {
						admit(JsonReader.from(entry, catalog + " package", "WPHX3500").string("wordpressHandle", "WPHX3500"));
					}
					// The base catalog admits the automatic JSX runtime's handle separately from packages.
					admit(document.object("react", "WPHX3500").string("wordpressHandle", "WPHX3500"));
					// WordPress's one copy of React, which wp-element uses too: a component in a .tsx file imports it by this name.
					admit("react");
					// The profile's block metadata and script handle catalogs name it: a component of an npm package may use createPortal.
					admit("react-dom");
					// The transport of Rest.use and Rest.call (assets/rest-editor.js).
					admit("wp-api-fetch");
				} else {
					for (entry in document.array("mappings", "WPHX3500")) {
						admit(JsonReader.from(entry, catalog + " mapping", "WPHX3500").string("handle", "WPHX3500"));
					}
				}
			} catch (failure:CliFailure) {
				throw failure;
			} catch (failure:Exception) {
				throw missingSdk("the browser SDK catalog " + catalog + " is invalid: " + failure.message);
			}
		}
		handles.sort((left, right) -> left < right ? -1 : left > right ? 1 : 0);
		return handles;
	}

	/**
		The WordPressHx SDK checkout exposed next to the CLI entry as
		`browser-sdk`, resolved, or null when there is none. The editor build
		and the markup package (PluginMarkupCompiler) compile with it.
	**/
	public static function exposedSdk():Null<String> {
		final arguments = NodeGlobals.process().argv;
		if (arguments.length < 2 || !Fs.existsSync(arguments[1])) {
			return null;
		}
		final candidate = Path.join(Path.dirname(Fs.realpathSync(Path.resolve(arguments[1]))), SDK_DIRECTORY);
		return Fs.existsSync(candidate) ? Fs.realpathSync(candidate) : null;
	}

	/** The WordPressHx browser SDK exposed next to the CLI entry as `browser-sdk`. */
	static function sdkRoot():String {
		final root = exposedSdk();
		if (root == null) {
			throw missingSdk("no browser-sdk directory is installed next to the CLI");
		}
		for (required in [
			"packages/gutenberg/profiles/hxx-common.hxml",
			"packages/gutenberg/haxe_libraries/genes-ts.hxml",
			"packages/gutenberg/build-tooling/webpack.config.cjs",
			"packages/build/src",
			"packages/hxx/src"
		]) {
			if (!Fs.existsSync(Path.join(root, required))) {
				throw missingSdk("the browser SDK is missing " + required);
			}
		}
		return root;
	}

	/**
		The arguments that make a JavaScript compile a Genes compile, with the
		Genes version of the editor compile, for `wphx test --targets node`.
		Genes then writes JavaScript modules, which Node runs without a bundler.
	**/
	public static function genesArguments():Array<String> {
		return IdeConfiguration.resolveLibraries(haxeShim(), Path.join(sdkRoot(), "packages/gutenberg"), ["-lib", "genes-ts"]);
	}

	/** The Haxe shim next to the active `lix`; it resolves the browser SDK's scoped Haxe libraries. */
	static function haxeShim():String {
		final shim = lixHaxeShim();
		if (shim == null) {
			throw missingSdk("no Lix Haxe shim is on PATH", INSTALL_LIX);
		}
		return shim;
	}

	/** The Haxe shim next to the first `lix` on PATH, or null. */
	public static function lixHaxeShim():Null<String> {
		final path = NodeGlobals.process().env.get("PATH");
		for (directory in (path == null ? "" : path).split(Path.delimiter)) {
			if (directory.length == 0) {
				continue;
			}
			final lix = Path.join(directory, "lix");
			final shim = Path.join(directory, "haxe");
			if (Fs.existsSync(lix) && Fs.existsSync(shim)) {
				return shim;
			}
		}
		return null;
	}

	/** How machine output names the files of an editor compile whose stage is `root` (MachinePaths). */
	static function editorPaths(context:ProjectContext, sdk:String, root:String):MachinePaths {
		return CompilerOutput.paths(context, [
			CompilerOutput.root(root, "<editor-build>", SourceOrigin.Generated),
			CompilerOutput.root(sdk, "<browser-sdk>", SourceOrigin.External)
		]);
	}

	static function readText(path:String, label:String, stage:String):String {
		if (!Fs.existsSync(path) || !Fs.lstatSync(path).isFile()) {
			throw new CliFailure("WPHX3501", label + " was not produced", 5, stage);
		}
		return Fs.readFileSync(path).toString("utf8");
	}

	static function missingSdk(message:String, fix = INSTALL_AGAIN):CliFailure {
		return new CliFailure("WPHX3500", "the editor build cannot run: " + message, 6, "haxe-typing-and-plan", null, [fix]);
	}

	static function temporaryPrefix():String {
		return Path.join(Fs.realpathSync(Os.tmpdir()), TEMPORARY_PREFIX);
	}

	static function removeTree(path:String):Void {
		if (!StringTools.startsWith(path, temporaryPrefix()) || !Fs.existsSync(path)) {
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
}
