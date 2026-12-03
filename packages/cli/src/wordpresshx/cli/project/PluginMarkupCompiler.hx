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
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.closedjson.JsonParser;
import wordpresshx.cli.closedjson.JsonReader;
import wordpresshx.cli.closedjson.JsonValue;

/** The markup package after reflaxe.php compiled it: its PHP classes, in the order the plugin loads them. */
typedef PluginMarkupCompilation = {
	/** `<entry package>.markup`. */
	final packageName:String;

	/** `<plugin namespace>\Markup`, the PHP namespace of every generated class. */
	final namespace:String;

	final files:Array<PluginEmittedFile>;
}

/**
	The markup package, `<entry package>.markup`, compiled through reflaxe.php
	with server HXX into the plugin's public PHP (ADR-005, ADR-011).

	Every module in the package is compiled, together with the project code
	it calls. reflaxe.php reports code it does not admit as a positioned
	error; nothing falls back to stock Haxe. Its classes are declared in the
	plugin's own PHP namespace, so two plugins cannot collide, and hook
	callbacks of the package return `ServerMarkup` through the generated
	adapter. The stock Haxe compiles type only the package's signatures
	(`WordPress.markupLane`).
**/
class PluginMarkupCompiler {
	static inline final TEMPORARY_PREFIX = "wordpresshx-markup-";
	static inline final OUTPUT_DIRECTORY = "includes/markup/";
	static inline final REFLAXE = "reflaxe:4.0.0-beta";
	static inline final PROFILE = "php74-modern-v1";
	static final MODULE_SEGMENT = ~/^[A-Za-z_][A-Za-z0-9_]*$/;
	static final GRAPH_PATH = ~/^(?:modules\/(?:[0-9]+_[A-Za-z_][A-Za-z0-9_]*\/)+[0-9]+_[A-Za-z_][A-Za-z0-9_]*|runtime\/ReflaxePhp[A-Za-z0-9]+Runtime)\.php$/;

	/** `<entry package>.markup`, where the entry package holds the configured entry point. */
	public static function packageName(context:ProjectContext):String {
		final parts = ProjectContract.string(context.bootstrap.config, "entryPoint", "project configuration").split(".");
		parts.pop();
		return parts.concat(["markup"]).join(".");
	}

	/** The project source root that holds the markup package directory, or null when the project has none. */
	public static function sourceRoot(context:ProjectContext):Null<String> {
		final relative = packageName(context).split(".").join("/");
		final roots:Array<String> = [];
		for (root in context.bootstrap.sourceRoots) {
			final directory = Path.resolve(context.bootstrap.root, root, relative);
			if (Fs.existsSync(directory) && Fs.lstatSync(directory).isDirectory()) {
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
		The arguments a stock Haxe compile of this project needs for the
		markup package: `ServerMarkup` on the class path and signature-only
		typing (`WordPress.markupLane`). Empty when the project has none.
	**/
	public static function stockArguments(context:ProjectContext):Array<String> {
		if (sourceRoot(context) == null) {
			return [];
		}
		return [
			"-cp",
			Path.join(requireSdk(context), "packages/hxx/src"),
			"-D",
			"wordpress-hx-markup-package=" + packageName(context),
			"--macro",
			"wordpresshx.WordPress.markupLane()"
		];
	}

	/** Compile the markup package, or return null when the project has none. */
	public static function compile(context:ProjectContext, plan:PluginPlan):Null<PluginMarkupCompilation> {
		final root = sourceRoot(context);
		if (root == null) {
			if (plan.markupCallbacks().length > 0) {
				throw invalid("the plugin plan names markup callbacks, but the project has no markup package");
			}
			return null;
		}
		final packageName = packageName(context);
		final markupDirectory = root + "/" + packageName.split(".").join("/");
		final modules = modules(context, markupDirectory, packageName);
		if (modules.length == 0) {
			throw new CliFailure("WPHX3600", "the markup package " + packageName + " has no Haxe modules", 6, "haxe-typing-and-plan", markupDirectory,
				["Add a module to the markup package or remove its directory."]);
		}
		final sdk = requireSdk(context);
		final haxe = PluginEditorBuild.lixHaxeShim();
		if (haxe == null) {
			throw missingSdk("no Lix Haxe shim is on PATH");
		}
		final reflaxe = reflaxeRoot();
		final namespace = plan.namespace + "\\Markup";
		final sourceRoot = Path.join(context.bootstrap.root, root);
		final temporaryRoot = Fs.mkdtempSync(Path.join(Fs.realpathSync(Os.tmpdir()), TEMPORARY_PREFIX));
		try {
			final graphRoot = Path.join(temporaryRoot, "graph");
			final arguments = [
				"-lib",
				"tink_hxx",
				"-cp",
				Path.join(sdk, "packages/hxx/src"),
				"-cp",
				Path.join(sdk, "compiler/reflaxe.php/src"),
				"-cp",
				Path.join(reflaxe, "src"),
				"-D",
				"reflaxe=4.0.0-beta",
				"--macro",
				"nullSafety(\"reflaxe\")",
				"--macro",
				"reflaxe.ReflectCompiler.Start()",
				"-cp",
				sourceRoot,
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
				"--macro",
				"wordpress.hx.hxx.ServerHxx.enable()"
			];
			for (module in modules) {
				arguments.push(module);
			}
			arguments.push("--macro");
			arguments.push("reflaxe.php.compiler.CompilerInit.Start()");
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
			if (result.status != 0) {
				final errors = [
					for (line in (Std.string(result.stderr) + "\n" + Std.string(result.stdout)).split("\n"))
						if (StringTools.trim(line).length > 0 && line.indexOf(" : Warning : ") < 0) line
				];
				final transcript = redact(context, sdk, reflaxe, temporaryRoot, errors.join("\n"));
				throw new CliFailure("WPHX2002", transcript.length == 0 ? "markup package typing failed" : transcript, 6, "haxe-typing-and-plan",
					markupDirectory, [
						"Fix the reported Haxe source error; code in the markup package must be code reflaxe.php compiles."
					]);
			}
			final compilation:PluginMarkupCompilation = {packageName: packageName, namespace: namespace, files: readGraph(context, graphRoot, namespace)};
			for (callback in plan.markupCallbacks()) {
				requireCallback(compilation, callback);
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
			} else if (stats.isFile() && StringTools.endsWith(name, ".hx") && MODULE_SEGMENT.match(name.substr(0, name.length - 3))) {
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

	/** The adapter calls a markup callback directly, so its class and method must be in the graph. */
	static function requireCallback(compilation:PluginMarkupCompilation, callback:PluginHookCallback):Void {
		final segments = callback.className.split(".");
		final path = OUTPUT_DIRECTORY + PhpArtifactLayout.typePath(callback.className, segments[segments.length - 1]);
		for (file in compilation.files) {
			if (file.relativePath == path) {
				final source = file.bytes.toString("utf8");
				if (source.indexOf("\nclass " + PhpArtifactLayout.className(segments) + " {\n") >= 0
					&& source.indexOf("\tpublic static function " + callback.methodName + "(") >= 0) {
					return;
				}
			}
		}
		throw invalid("reflaxe.php output has no class method for the markup callback " + callback.identity());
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
	static function reflaxeRoot():String {
		final result:ChildProcessSpawnSyncResult = ChildProcess.spawnSync("haxelib", ["libpath", REFLAXE], {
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

	static function redact(context:ProjectContext, sdk:String, reflaxe:String, temporaryRoot:String, text:String):String {
		var result = text;
		for (replacement in [
			{from: temporaryRoot + "/", to: "<markup-build>/"},
			{from: context.bootstrap.root + "/", to: ""},
			{from: sdk + "/", to: "<browser-sdk>/"},
			{from: Path.join(reflaxe, "/"), to: "<reflaxe>/"}
		]) {
			result = StringTools.replace(result, replacement.from, replacement.to);
		}
		return result;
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
