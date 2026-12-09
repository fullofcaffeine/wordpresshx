package wordpresshx.cli.project;

import haxe.DynamicAccess;
import haxe.Exception;
import js.lib.Error;
import js.node.ChildProcess;
import js.node.ChildProcess.ChildProcessSpawnSyncResult;
import js.node.Fs;
import js.node.Os;
import js.node.Path;
import wordpress.hx.compiler.php.profile.WordPressRestArgument;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.NodeGlobals;
import wordpresshx.cli.closedjson.JsonParser;
import wordpresshx.cli.closedjson.JsonReader;
import wordpresshx.cli.closedjson.JsonValue;
import wordpresshx.cli.project.PluginBlockRender.PluginBlockAttribute;
import wordpresshx.cli.project.PluginBlockRender.PluginBlockValue;
import wordpresshx.plan.PluginPlan;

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
}

/** The editor compile after Genes typed it: strict TSX in a private directory, and the plan's blocks. */
typedef PluginEditorCompilation = {
	final temporaryRoot:String;

	/** The entry point's source file, for diagnostics. */
	final entryPath:Null<String>;

	final blocks:Array<PluginEditorBlock>;
}

/**
	The browser half of a plugin build. Genes compiles the packaged
	`wordpresshx.EditorEntry` with the project's sources: its `main` registers
	the editor views of every block that `WordPress.plugin` declares in the
	entry point, and the Gutenberg block builder writes each block's
	`block.json`. The official `@wordpress/scripts` build bundles the TSX into
	one editor script, `editor/editor.js`, with its dependency file
	`editor/editor.asset.php`; every block's `block.json` names that script.
	This compile sees the markup package as stubs (`WordPress.stubPackage`).
**/
class PluginEditorBuild {
	static inline final TEMPORARY_PREFIX = "wordpresshx-editor-";
	static inline final SDK_DIRECTORY = "browser-sdk";

	/** The exact profile's browser HXX data in the SDK: the base catalog and the catalogs layered on it. */
	static inline final PROFILE_DIRECTORY = "packages/gutenberg/src/wordpress/hx/gutenberg/profile";

	static inline final BASE_CATALOG = "wp70-release.browser-hxx.json";
	static final CATALOG_FILE = ~/^wp70-release\.([a-z][a-z0-9]*(?:-[a-z0-9]+)*)\.browser-hxx\.json$/;

	/** The plugin's one editor script, from the plugin root; each `block.json` names it as `file:../../editor/editor.js`. */
	public static inline final EDITOR_SCRIPT = "editor/editor.js";

	public static inline final EDITOR_ASSET = "editor/editor.asset.php";

	static final INTEGER = ~/^(?:0|-?[1-9][0-9]*)$/;
	static final ERROR_LINE = ~/^([^:\s][^:]*\.hx):[0-9]+: (?:characters|lines) [0-9]+-[0-9]+ : /;
	static final MODULE_FILE = ~/(\.[a-z0-9]+)?\.hx$/;
	static final ASSET = ~/^<\?php return array\('dependencies' => array\(((?:'[a-z0-9-]+'(?:, '[a-z0-9-]+')*)?)\), 'version' => '([0-9a-f]{20})'\);\n$/;
	static final PUBLISHED_ASSET = ~/^<\?php return array\('dependencies' => array\(((?:'[a-z0-9-]+'(?:, '[a-z0-9-]+')*)?)\), 'version' => '([0-9a-f]{20})', 'handle' => '(wphx-[a-z0-9]+(?:-[a-z0-9]+)*-editor)'\);\n$/;

	/** Files `@wordpress/scripts` writes for one entry; only `editor.js` and `editor.asset.php` are published. */
	static final BUNDLE_FILES = [
		"editor.asset.php",
		"editor.js",
		"editor.js.map",
		"externalized-dependencies.json"
	];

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

	/** Type the plan's blocks with Genes. Haxe errors fail as WPHX2002 with project-relative positions. */
	public static function compile(context:ProjectContext, plan:PluginPlan):PluginEditorCompilation {
		final sdk = sdkRoot();
		final haxe = haxeShim();
		final entryPoint = PluginMacroRuntime.entryPoint(context);
		final entry = entryPath(context, entryPoint);
		// Genes refuses an output path below a symbolic link, such as macOS's /var/folders.
		final temporaryRoot = Fs.mkdtempSync(temporaryPrefix());
		try {
			final tsxRoot = Path.join(temporaryRoot, "tsx");
			final metadataRoot = Path.join(temporaryRoot, "metadata");
			final apiRoot = Path.join(temporaryRoot, "api");
			final planPath = Path.join(temporaryRoot, "static-block-plan.json");
			Fs.mkdirSync(tsxRoot, 0x1c0);
			Fs.mkdirSync(metadataRoot, 0x1c0);
			PluginMacroRuntime.writeEditorApi(apiRoot);
			final sourceRoots = [
				for (root in context.bootstrap.sourceRoots)
					Path.resolve(context.bootstrap.root, root)
			];
			final arguments = [
				"profiles/hxx-common.hxml",
				"-cp",
				"../build/src",
				"-D",
				"wordpress_hx_browser_hxx_catalog=" + catalogIds(sdk).join(","),
				"-cp",
				apiRoot
			];
			for (root in sourceRoots) {
				arguments.push("-cp");
				arguments.push(root);
			}
			for (argument in [
				"-main",
				PluginMacroRuntime.EDITOR_ENTRY_CLASS,
				// WordPress.plugin reads only its blocks in this compile.
				"-D",
				"wordpress-hx-editor",
				"-D",
				"wordpress-hx-project-id=" + plan.slug,
				"-D",
				"wordpress-hx-entry-point=" + entryPoint,
				"-D",
				"wordpress-hx-source-roots=" + sourceRoots.join(","),
				// The markup package is server code: this compile sees it as stubs.
				"--macro",
				"wordpresshx.WordPress.stubPackage('" + PluginMarkupCompiler.packageName(context) + "')",
				"-D",
				"wordpress_hx_block_editor_script=" + EDITOR_SCRIPT,
				"-D",
				"wordpress_hx_static_block_plan=" + planPath,
				"-D",
				"wordpress_hx_static_block_output=" + metadataRoot,
				"-js",
				Path.join(tsxRoot, "editor.tsx")
			]) {
				arguments.push(argument);
			}
			final result:ChildProcessSpawnSyncResult = ChildProcess.spawnSync(haxe, arguments, {
				cwd: Path.join(sdk, "packages/gutenberg"),
				encoding: "utf8",
				timeout: 300000,
				stdio: ["ignore", "pipe", "pipe"]
			});
			if (result.error != null) {
				throw new CliFailure("WPHX2001", "could not start the Lix Haxe shim for the editor compile", 6, "haxe-typing-and-plan", entry, [
					"Install the exact Lix package and run lix download in the browser SDK's packages/gutenberg directory."
				]);
			}
			if (result.status != 0) {
				final errors = [
					for (line in (Std.string(result.stderr) + "\n" + Std.string(result.stdout)).split("\n"))
						if (StringTools.trim(line).length > 0 && line.indexOf(" : Warning : ") < 0) line
				];
				final transcript = redact(context, sdk, temporaryRoot, errors.join("\n"));
				final hints = serverModuleHints(context, entry, transcript);
				throw new CliFailure("WPHX2002", transcript.length == 0 ? "editor compile typing failed" : hints.concat([transcript]).join("\n"), 6,
					"haxe-typing-and-plan", entry, ["Fix the reported Haxe source error and rerun the command."]);
			}
			return {
				temporaryRoot: temporaryRoot,
				entryPath: entry,
				blocks: readBlocks(planPath, metadataRoot, plan, entry)
			};
		} catch (failure:Exception) {
			removeTree(temporaryRoot);
			throw failure;
		} catch (failure:Error) {
			removeTree(temporaryRoot);
			throw failure;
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
			if (!ERROR_LINE.match(line)) {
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
		Bundle the TSX with the official WordPress build and return the files
		the plugin publishes: each block's `block.json`, and the one editor
		script with its dependency file. That file also names the script's
		handle, `wphx-<slug>-editor`: WordPress 7.0 registers a `block.json`
		script under the handle its asset file names and registers it once
		(register_block_script_handle in wp-includes/blocks.php), so every
		block of the plugin shares it and the editor loads it once. The
		prefix keeps it apart from core handles such as `code-editor`.
	**/
	public static function bundle(context:ProjectContext, compilation:PluginEditorCompilation):Array<PluginEmittedFile> {
		final sdk = sdkRoot();
		final tooling = Path.join(sdk, "packages/gutenberg/build-tooling");
		final wpScripts = Path.join(tooling, "node_modules/@wordpress/scripts/bin/wp-scripts.js");
		if (!Fs.existsSync(wpScripts)) {
			throw missingSdk("the browser SDK has no installed @wordpress/scripts build tooling");
		}
		final tsxRoot = Path.join(compilation.temporaryRoot, "tsx");
		final bundleRoot = Path.join(compilation.temporaryRoot, "bundle");
		Fs.writeFileSync(Path.join(tsxRoot, "package.json"), Fs.readFileSync(Path.join(tooling, "package.json")));
		Fs.symlinkSync(Path.join(tooling, "node_modules"), Path.join(tsxRoot, "node_modules"), "dir");
		final environment = bundlerEnvironment(compilation.temporaryRoot, tsxRoot);
		final result:ChildProcessSpawnSyncResult = ChildProcess.spawnSync(NodeGlobals.process().execPath, [
			wpScripts,
			"build",
			"editor.tsx",
			"--config",
			Path.join(tooling, "webpack.config.cjs"),
			"--output-path",
			bundleRoot
		], {
			cwd: tsxRoot,
			env: environment,
			encoding: "utf8",
			timeout: 600000,
			stdio: ["ignore", "pipe", "pipe"]
		});
		if (result.error != null || result.status != 0) {
			final transcript = redact(context, sdk, compilation.temporaryRoot, StringTools.trim(Std.string(result.stdout) + "\n" + Std.string(result.stderr)));
			throw new CliFailure("WPHX3503", "the official WordPress editor bundle failed: " + transcript, 6, "asset-build", compilation.entryPath,
				["Rerun wphx build; report the transcript if the generated TSX does not bundle."]);
		}
		validateBundleInventory(bundleRoot, compilation.entryPath);
		final script = readText(Path.join(bundleRoot, "editor.js"), "editor bundle", "asset-build");
		final asset = readText(Path.join(bundleRoot, "editor.asset.php"), "editor asset file", "asset-build");
		final admitted = admittedHandles(sdk);
		validateAsset(asset, admitted);
		final published = publishedAsset(asset, scriptHandle(context));
		validatePublishedAsset(published, admitted, scriptHandle(context));
		final files = [
			for (block in compilation.blocks)
				new PluginEmittedFile(BlockAsset, "block-metadata", "blocks/" + block.slug + "/block.json", block.metadata)
		];
		files.push(new PluginEmittedFile(BlockAsset, "block-editor-script", EDITOR_SCRIPT, script));
		files.push(new PluginEmittedFile(BlockAsset, "block-editor-asset", EDITOR_ASSET, published));
		return files;
	}

	/** The editor script's handle: `wphx-` and the plugin slug, then `-editor`. */
	public static function scriptHandle(context:ProjectContext):String {
		return "wphx-" + PluginPlanReader.configuredProjectId(context) + "-editor";
	}

	/** The dependency file `@wordpress/scripts` wrote, with the script's handle added. */
	static function publishedAsset(asset:String, handle:String):String {
		if (!ASSET.match(asset)) {
			throw new CliFailure("WPHX3504", "editor.asset.php differs from the dependency file format of @wordpress/scripts 31.5.0", 6, "asset-build");
		}
		return "<?php return array('dependencies' => array(" + ASSET.matched(1) + "), 'version' => '" + ASSET.matched(2) + "', 'handle' => '" + handle
			+ "');\n";
	}

	/** The published dependency file: the format above, with the plugin's handle and only admitted dependencies. */
	static function validatePublishedAsset(source:String, admitted:Array<String>, handle:String):Void {
		if (!PUBLISHED_ASSET.match(source) || PUBLISHED_ASSET.matched(3) != handle) {
			throw new CliFailure("WPHX3504", "the published editor.asset.php is not the dependency file with the handle " + handle, 6, "asset-build");
		}
		validateAsset("<?php return array('dependencies' => array("
			+ PUBLISHED_ASSET.matched(1)
			+ "), 'version' => '"
			+ PUBLISHED_ASSET.matched(2)
			+ "');\n",
			admitted);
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
	static function validateBundleInventory(bundleRoot:String, entry:Null<String>):Void {
		final names = Fs.existsSync(bundleRoot) ? Fs.readdirSync(bundleRoot) : [];
		names.sort((left, right) -> left < right ? -1 : left > right ? 1 : 0);
		final unexpected = [for (name in names) if (BUNDLE_FILES.indexOf(name) < 0) name];
		final missing = [
			for (name in ["editor.asset.php", "editor.js"])
				if (names.indexOf(name) < 0) name
		];
		if (unexpected.length > 0 || missing.length > 0) {
			throw new CliFailure("WPHX3505",
				"the editor bundle must be exactly editor.js, editor.asset.php, and their source map and dependency report; " +
				(unexpected.length > 0 ? "it also produced "
					+ unexpected.join(", ") : "it is missing "
					+ missing.join(", ")),
				6, "asset-build", entry, [
					"Remove the dynamic import or stylesheet import from the editor views; split chunks and editor CSS are not published yet."
				]);
		}
	}

	public static function discard(compilation:PluginEditorCompilation):Void {
		removeTree(compilation.temporaryRoot);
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
	static function readBlocks(planPath:String, metadataRoot:String, plan:PluginPlan, entry:Null<String>):Array<PluginEditorBlock> {
		final compiled:Array<{name:String, isDynamic:Bool, attributes:String}> = [];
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
			throw new CliFailure("WPHX3501", "the static block plan from the editor compile is invalid: " + failure.message, 6, "haxe-typing-and-plan", entry);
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
				6, "haxe-typing-and-plan", entry, ["Rebuild; the plugin plan and the editor compile must come from the same build."]);
		}
		final blocks:Array<PluginEditorBlock> = [];
		for (block in plan.blocks) {
			final slug = block.name.substr(block.name.indexOf("/") + 1);
			final metadata = readText(Path.join(metadataRoot, "blocks", slug, "block.json"), "block.json for " + block.name, "haxe-typing-and-plan");
			validateMetadata(metadata, block.name, entry);
			final render = block.render;
			blocks.push({
				name: block.name,
				slug: slug,
				metadata: metadata,
				render: render == null ? null : blockRender(block, render, metadata, entry)
			});
		}
		return blocks;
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
				case BlockString(_): HookString;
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
			attribute.exact(attribute.has("role") ? ["default", "role", "type"] : ["default", "type"], "WPHX3501");
			final value:PluginBlockValue = switch [type, attribute.value("default", "WPHX3501")] {
				case ["string", StringValue(text)]: BlockString(text);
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
		return new CliFailure("WPHX3301", "the dynamic block " + name + " differs between the plugin plan and the editor compile: " + reason, 6,
			"haxe-typing-and-plan", entry, ["Rebuild; the plugin plan and the editor compile must come from the same build."]);
	}

	static function validateMetadata(source:String, name:String, entry:Null<String>):Void {
		try {
			final metadata = JsonReader.from(JsonParser.parse(source), "block.json", "WPHX3501");
			if (metadata.string("name", "WPHX3501") != name
				|| metadata.string("editorScript", "WPHX3501") != "file:../../" + EDITOR_SCRIPT) {
				throw new CliFailure("WPHX3501", "block.json for " + name + " does not name the block or the plugin's editor script " + EDITOR_SCRIPT, 6,
					"haxe-typing-and-plan", entry);
			}
		} catch (failure:CliFailure) {
			throw failure;
		} catch (failure:Exception) {
			throw new CliFailure("WPHX3501", "block.json for " + name + " is invalid: " + failure.message, 6, "haxe-typing-and-plan", entry);
		}
	}

	/** Accept only the exact file `@wordpress/scripts` writes, with handles the exact profile admits. */
	static function validateAsset(source:String, admitted:Array<String>):Void {
		if (!ASSET.match(source)) {
			throw new CliFailure("WPHX3504", "editor.asset.php differs from the dependency file format of @wordpress/scripts 31.5.0", 6, "asset-build");
		}
		final list = ASSET.matched(1);
		final handles = list.length == 0 ? [] : [for (quoted in list.split(", ")) quoted.substr(1, quoted.length - 2)];
		for (handle in handles) {
			if (admitted.indexOf(handle) < 0) {
				throw new CliFailure("WPHX3504",
					"the editor bundle depends on script handle " + handle + ", which the wp70-release browser catalogs do not admit", 6, "asset-build", null,
					["Import only the WordPress packages the exact browser profile admits."]);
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
		packages and its JSX runtime, and every handle that a catalog maps a
		WordPress package request to (its `mappings`, which the profile checks
		pin to WordPress 7.0's script-loader-packages.php). For wp70-release
		these are react-jsx-runtime, wp-block-editor, wp-blocks, wp-components,
		wp-data, wp-editor, wp-element, wp-i18n and wp-plugins.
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

	/** The Haxe shim next to the active `lix`; it resolves the browser SDK's scoped Haxe libraries. */
	static function haxeShim():String {
		final shim = lixHaxeShim();
		if (shim == null) {
			throw missingSdk("no Lix Haxe shim is on PATH");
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

	static function redact(context:ProjectContext, sdk:String, temporaryRoot:String, text:String):String {
		var result = text;
		for (replacement in [
			{from: context.bootstrap.root + "/", to: ""},
			{from: sdk + "/", to: "<browser-sdk>/"},
			{from: temporaryRoot + "/", to: "<editor-build>/"}
		]) {
			result = StringTools.replace(result, replacement.from, replacement.to);
		}
		return result;
	}

	static function readText(path:String, label:String, stage:String):String {
		if (!Fs.existsSync(path) || !Fs.lstatSync(path).isFile()) {
			throw new CliFailure("WPHX3501", label + " was not produced", 6, stage);
		}
		return Fs.readFileSync(path).toString("utf8");
	}

	static function missingSdk(message:String):CliFailure {
		return new CliFailure("WPHX3500", "the editor build cannot run: " + message, 7, "haxe-typing-and-plan", null, [
			"Expose the WordPressHx browser SDK next to the CLI (scripts/scaffold/expose-browser-sdk.sh), install its Gutenberg build tooling, and run lix download in packages/gutenberg."
		]);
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
