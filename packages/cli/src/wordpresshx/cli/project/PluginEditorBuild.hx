package wordpresshx.cli.project;

import haxe.DynamicAccess;
import haxe.Exception;
import js.lib.Error;
import js.node.ChildProcess;
import js.node.ChildProcess.ChildProcessSpawnSyncResult;
import js.node.Fs;
import js.node.Os;
import js.node.Path;
import wordpress.hx.compiler.php.profile.WordPressBlockRegistration;
import wordpress.hx.compiler.php.profile.WordPressRestArgument;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.NodeGlobals;
import wordpresshx.cli.closedjson.JsonParser;
import wordpresshx.cli.closedjson.JsonReader;
import wordpresshx.cli.closedjson.JsonValue;
import wordpresshx.cli.project.PluginBlockRender.PluginBlockAttribute;
import wordpresshx.cli.project.PluginBlockRender.PluginBlockValue;

/**
	One block that the editor entry declared, with the `block.json` Haxe
	generated for it. A dynamic block (`DynamicBlock.register`) also names
	the markup-package function that renders it on the server.
**/
typedef PluginEditorBlock = {
	final name:String;
	final slug:String;
	final metadata:String;
	final render:Null<PluginBlockRender>;
}

/** The editor entry after Genes typed it: strict TSX in a private directory, and its blocks. */
typedef PluginEditorCompilation = {
	final temporaryRoot:String;
	final entryClass:String;
	final entryPath:String;
	final blocks:Array<PluginEditorBlock>;
}

/**
	The browser half of a plugin build. The module `<entry package>.editor.Editor`
	is the editor entry: Genes compiles it to strict TSX, its
	`StaticBlock.register` or `DynamicBlock.register` call writes the block's
	`block.json`, and the official `@wordpress/scripts` build bundles the TSX
	into `editor.js` plus the `editor.asset.php` dependency file WordPress
	reads. A dynamic block's render function is in the markup package, which
	this browser compile names but never types.
**/
class PluginEditorBuild {
	static inline final TEMPORARY_PREFIX = "wordpresshx-editor-";
	static inline final SDK_DIRECTORY = "browser-sdk";
	static inline final CATALOG = "static-block";
	static final CLASS_PATH = ~/^[a-z][A-Za-z0-9_]*(?:\.[a-z][A-Za-z0-9_]*)*\.[A-Z][A-Za-z0-9_]*$/;
	static final IDENTIFIER = ~/^[A-Za-z_][A-Za-z0-9_]*$/;
	static final INTEGER = ~/^(?:0|-?[1-9][0-9]*)$/;
	static final ASSET = ~/^<\?php return array\('dependencies' => array\(((?:'[a-z0-9-]+'(?:, '[a-z0-9-]+')*)?)\), 'version' => '([0-9a-f]{20})'\);\n$/;

	/** Files `@wordpress/scripts` writes for one entry; only `editor.js` and `editor.asset.php` are published. */
	static final BUNDLE_FILES = [
		"editor.asset.php",
		"editor.js",
		"editor.js.map",
		"externalized-dependencies.json"
	];

	/** The editor entry class, or null when no source root contains `<entry package>/editor/Editor.hx`. */
	public static function entryClass(context:ProjectContext):Null<String> {
		final parts = ProjectContract.string(context.bootstrap.config, "entryPoint", "project configuration").split(".");
		parts.pop();
		final className = parts.concat(["editor", "Editor"]).join(".");
		return entryPath(context, className) == null ? null : className;
	}

	/** Type the editor entry with Genes. Haxe errors fail as WPHX2002 with project-relative positions. */
	public static function compile(context:ProjectContext, entryClass:String):PluginEditorCompilation {
		final entry = entryPath(context, entryClass);
		if (entry == null) {
			throw new CliFailure("WPHX3500", "editor entry " + entryClass + " disappeared before typing", 6, "haxe-typing-and-plan");
		}
		final sdk = sdkRoot();
		final haxe = haxeShim();
		// Genes refuses an output path below a symbolic link, such as macOS's /var/folders.
		final temporaryRoot = Fs.mkdtempSync(temporaryPrefix());
		try {
			final tsxRoot = Path.join(temporaryRoot, "tsx");
			final metadataRoot = Path.join(temporaryRoot, "metadata");
			final planPath = Path.join(temporaryRoot, "static-block-plan.json");
			Fs.mkdirSync(tsxRoot, 0x1c0);
			Fs.mkdirSync(metadataRoot, 0x1c0);
			final arguments = [
				"profiles/hxx-common.hxml",
				"-cp",
				"../build/src",
				"-D",
				"wordpress_hx_browser_hxx_catalog=" + CATALOG
			];
			for (root in context.bootstrap.sourceRoots) {
				arguments.push("-cp");
				arguments.push(Path.resolve(context.bootstrap.root, root));
			}
			for (argument in [
				"-main",
				entryClass,
				"-D",
				"wordpress_hx_static_block_plan=" + planPath,
				"-D",
				"wordpress_hx_static_block_output=" + metadataRoot,
				// One bundle in one block directory: a second block registration fails at its own call.
				"-D",
				"wordpress_hx_static_block_limit=1",
				// A dynamic block's render function must be in the markup package.
				"-D",
				"wordpress_hx_block_render_package=" + PluginMarkupCompiler.packageName(context),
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
				throw new CliFailure("WPHX2001", "could not start the Lix Haxe shim for the editor entry", 6, "haxe-typing-and-plan", entry, [
					"Install the exact Lix package and run lix download in the browser SDK's packages/gutenberg directory."
				]);
			}
			if (result.status != 0) {
				final errors = [
					for (line in (Std.string(result.stderr) + "\n" + Std.string(result.stdout)).split("\n"))
						if (StringTools.trim(line).length > 0 && line.indexOf(" : Warning : ") < 0) line
				];
				final transcript = redact(context, sdk, temporaryRoot, errors.join("\n"));
				throw new CliFailure("WPHX2002", transcript.length == 0 ? "editor entry typing failed" : transcript, 6, "haxe-typing-and-plan", entry,
					["Fix the reported Haxe source error and rerun the command."]);
			}
			final blocks = readBlocks(planPath, metadataRoot, entry, PluginMarkupCompiler.packageName(context));
			return {
				temporaryRoot: temporaryRoot,
				entryClass: entryClass,
				entryPath: entry,
				blocks: blocks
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
		Bundle the TSX with the official WordPress build and return the files
		each block directory publishes: `block.json`, `editor.js`, and the
		unchanged `editor.asset.php`.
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
		validateAsset(asset, admittedHandles(sdk));
		final block = compilation.blocks[0];
		final directory = "blocks/" + block.slug + "/";
		return [
			new PluginEmittedFile(BlockAsset, "block-metadata", directory + "block.json", block.metadata),
			new PluginEmittedFile(BlockAsset, "block-editor-script", directory + "editor.js", script),
			new PluginEmittedFile(BlockAsset, "block-editor-asset", directory + "editor.asset.php", asset)
		];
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
	static function validateBundleInventory(bundleRoot:String, entry:String):Void {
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
					"Remove the dynamic import or stylesheet import from the editor entry; split chunks and editor CSS are not published yet."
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

	static function readBlocks(planPath:String, metadataRoot:String, entry:String, renderPackage:String):Array<PluginEditorBlock> {
		if (!Fs.existsSync(planPath)) {
			throw singleBlock("the editor entry declares no block", entry);
		}
		final names:Array<String> = [];
		final renders:Array<Null<JsonValue>> = [];
		try {
			final plan = JsonReader.from(JsonParser.parse(readText(planPath, "static block plan", "haxe-typing-and-plan")), "static block plan", "WPHX3501");
			for (value in plan.array("blocks", "WPHX3501")) {
				final block = JsonReader.from(value, "static block", "WPHX3501");
				names.push(block.string("name", "WPHX3501"));
				renders.push(block.has("render") ? block.value("render", "WPHX3501") : null);
			}
		} catch (failure:Exception) {
			throw new CliFailure("WPHX3501", "the static block plan from the editor entry is invalid: " + failure.message, 6, "haxe-typing-and-plan", entry);
		}
		if (names.length != 1) {
			throw singleBlock("the editor entry declares " + names.length + " blocks", entry);
		}
		final blocks:Array<PluginEditorBlock> = [];
		for (index in 0...names.length) {
			final name = names[index];
			if (!WordPressBlockRegistration.isBlockName(name)) {
				throw new CliFailure("WPHX3501", "the static block plan names an invalid block " + name, 6, "haxe-typing-and-plan", entry);
			}
			final slug = name.substr(name.indexOf("/") + 1);
			final metadata = readText(Path.join(metadataRoot, "blocks", slug, "block.json"), "block.json for " + name, "haxe-typing-and-plan");
			validateMetadata(metadata, name, entry);
			final render = renders[index];
			blocks.push({
				name: name,
				slug: slug,
				metadata: metadata,
				render: render == null ? null : readRender(render, metadata, name, renderPackage, entry)
			});
		}
		return blocks;
	}

	/**
		A dynamic block's render function, with its parameters checked against
		the block's `block.json`. The render adapter type-checks each attribute
		with these types and uses these defaults for a missing one, so they
		must be exactly what WordPress reads: every attribute, each a string,
		integer, or boolean with a default of that type, and no `source`.
	**/
	static function readRender(value:JsonValue, metadata:String, name:String, renderPackage:String, entry:String):PluginBlockRender {
		try {
			final render = JsonReader.from(value, "render of " + name, "WPHX3501");
			render.exact(["className", "methodName", "parameters"], "WPHX3501");
			final className = render.string("className", "WPHX3501");
			final methodName = render.string("methodName", "WPHX3501");
			if (!StringTools.startsWith(className, renderPackage + ".") || !CLASS_PATH.match(className) || !IDENTIFIER.match(methodName)) {
				throw invalidRender(name, "its render function " + className + "." + methodName + " is not in the markup package " + renderPackage, entry);
			}
			final attributes = blockAttributes(metadata, name, entry);
			final names = render.strings("parameters", "WPHX3501");
			final parameters:Array<PluginBlockAttribute> = [];
			for (parameter in names) {
				final attribute = Lambda.find(attributes, candidate -> candidate.name == parameter);
				if (attribute == null || Lambda.exists(parameters, listed -> listed.name == parameter)) {
					throw invalidRender(name, "its render parameters do not name each block.json attribute once", entry);
				}
				parameters.push(attribute);
			}
			if (parameters.length != attributes.length) {
				throw invalidRender(name, "its render parameters do not name each block.json attribute once", entry);
			}
			return {className: className, methodName: methodName, parameters: parameters};
		} catch (failure:CliFailure) {
			throw failure;
		} catch (failure:Exception) {
			throw invalidRender(name, failure.message, entry);
		}
	}

	static function blockAttributes(metadata:String, name:String, entry:String):Array<PluginBlockAttribute> {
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

	static function invalidRender(name:String, reason:String, entry:String):CliFailure {
		return new CliFailure("WPHX3501", "the dynamic block " + name + " in the static block plan is invalid: " + reason, 6, "haxe-typing-and-plan", entry,
			["Report the editor entry and the exact SDK; nothing was published."]);
	}

	static function validateMetadata(source:String, name:String, entry:String):Void {
		try {
			final metadata = JsonReader.from(JsonParser.parse(source), "block.json", "WPHX3501");
			if (metadata.string("name", "WPHX3501") != name || metadata.string("editorScript", "WPHX3501") != "file:./editor.js") {
				throw new CliFailure("WPHX3501", "block.json for " + name + " does not name the block or its adjacent editor.js", 6, "haxe-typing-and-plan",
					entry);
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

	/** Script handles of the base browser HXX catalog (packages and the JSX runtime) and the static block catalog. */
	static function admittedHandles(sdk:String):Array<String> {
		final handles:Array<String> = [];
		for (catalog in ["wp70-release.browser-hxx.json", "wp70-release.static-block.browser-hxx.json"]) {
			final path = Path.join(sdk, "packages/gutenberg/src/wordpress/hx/gutenberg/profile", catalog);
			try {
				final document = JsonReader.from(JsonParser.parse(readText(path, "browser catalog", "asset-build")), catalog, "WPHX3500");
				for (entry in document.array("packages", "WPHX3500")) {
					handles.push(JsonReader.from(entry, catalog + " package", "WPHX3500").string("wordpressHandle", "WPHX3500"));
				}
				// The base catalog admits the automatic JSX runtime's handle separately from packages.
				if (document.has("react")) {
					handles.push(document.object("react", "WPHX3500").string("wordpressHandle", "WPHX3500"));
				}
			} catch (failure:CliFailure) {
				throw failure;
			} catch (failure:Exception) {
				throw missingSdk("the browser SDK catalog " + catalog + " is invalid: " + failure.message);
			}
		}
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

	static function singleBlock(message:String, entry:String):CliFailure {
		return new CliFailure("WPHX3502", message + "; this build bundles exactly one block per plugin", 6, "haxe-typing-and-plan", entry, [
			"Declare exactly one StaticBlock.register or DynamicBlock.register call in the editor entry."
		]);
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
