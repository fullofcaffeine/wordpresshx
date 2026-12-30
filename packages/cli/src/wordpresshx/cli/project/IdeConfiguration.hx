package wordpresshx.cli.project;

import js.node.Buffer;
import js.node.ChildProcess;
import js.node.ChildProcess.ChildProcessSpawnSyncResult;
import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.CliFailure;

/**
	The project's editor configuration: one hxml for each of wphx's compiles
	of the project, which a Haxe language server, such as the VS Code Haxe
	extension's, loads to answer hover, completion, signature help, go to
	definition and diagnostics requests:

	- `server.hxml`, the typing compile (CompilerRunner.typePlugin): the
	  entry point, hook callbacks and route handlers, and the tests; the
	  markup package as signatures and the editor package as stubs;
	- `editor.hxml`, the editor compile (PluginEditorBuild) of the editor
	  package's browser code;
	- `markup.hxml`, the reflaxe.php compile (PluginMarkupCompiler) of the
	  markup package's server HXX.

	Each is built with the functions that build the compile's own arguments,
	so it cannot drift from what wphx compiles. Haxe runs it in the project
	root, the language server's working directory, so the project's paths are
	relative; the SDK's paths and its Haxe libraries, which the Lix shim
	resolves here, are absolute. The compile-time API is written below
	`api/`. A compile that cannot be configured yet, such as the editor
	compile of a plugin whose editor package has no module, includes
	`server.hxml` instead, with a comment that says why. Beside them,
	`guide/` holds the pages for coding agents (AgentGuide).

	The files are machine-local, below `.wphx/runtime/`, which the scaffold's
	`.gitignore` leaves out of Git. `wphx new` writes them for the new
	project, and `wphx build` and `wphx dev` write them again before each
	typing compile, rewriting a file only when its bytes change; `wphx check`
	writes nothing. The `.vscode/settings.json` of a new project names them
	(ScaffoldRenderer.vscodeSettings).
**/
class IdeConfiguration {
	public static inline final DIRECTORY = ".wphx/runtime/ide";
	public static inline final SERVER = DIRECTORY + "/server.hxml";
	public static inline final EDITOR = DIRECTORY + "/editor.hxml";
	public static inline final MARKUP = DIRECTORY + "/markup.hxml";

	static inline final API = DIRECTORY + "/api";

	/** The plugin plan that the server configuration's full compiles, such as the diagnostics request, write. */
	static inline final PLAN = DIRECTORY + "/plugin-plan.json";

	/** The editor compile's output, which `--no-output` keeps it from writing; `-js` makes it a JavaScript compile. */
	static inline final EDITOR_OUTPUT = DIRECTORY + "/editor/editor.tsx";

	/** Where reflaxe.php writes the markup package's PHP when the language server runs a compile that is not a display request. */
	static inline final MARKUP_OUTPUT = DIRECTORY + "/markup";

	/**
		Tells `WordPress.plugin` that an editor runs the compile (WordPress.hx,
		`IDE_DEFINE`): it then reports an error from inside its declarations
		so that Haxe 4.3.7 lists it among the editor's diagnostics. The errors
		of values that can be null are listed for the same reason
		(`WordPress.requireNullSafety`).
	**/
	static final IDE_DEFINE = ["-D", "wordpress-hx-ide"];

	static final HEADER = [
		"# wphx writes this file for Haxe language servers, such as the one of the VS Code Haxe extension.",
		"# wphx new, wphx build and wphx dev write it again, so an edit here is lost."
	];

	/** The arguments that `resolveLibraries` returned for each working directory and argument list, in this process. */
	static final resolved:Map<String, Array<String>> = [];

	/** Write the editor configuration of `context`'s project. */
	public static function write(context:ProjectContext, requireFresh:Bool = false):Void {
		final root = context.bootstrap.root;
		requireDirectory(root, ".wphx/runtime");
		if (requireFresh) {
			// A folder appearing after scaffold preflight must not be synchronized as our own.
			Fs.mkdirSync(Path.join(root, DIRECTORY), 0x1c0);
		} else {
			requireDirectory(root, DIRECTORY);
		}
		for (directory in [API, DIRECTORY + "/guide", AgentGuide.DIRECTORY]) {
			requireDirectory(root, directory);
		}
		final invocation = PluginMacroRuntime.prepareIde(context, API, PLAN);
		writeHxml(root, SERVER,
			hxmlLines(IDE_DEFINE.concat(PluginMacroRuntime.compilerArguments(invocation))
				.concat(CompilerRunner.serverArguments(context))
				.concat([CompilerRunner.HXML_PATH])));
		writeHxml(root, EDITOR, editorLines(context));
		writeHxml(root, MARKUP, markupLines(context));
		AgentGuide.write(context);
	}

	/** `relative` below the project root as a real directory, made when missing; a link or a file there fails as WPHX1008. */
	static function requireDirectory(root:String, relative:String):Void {
		final present = try {
			Fs.lstatSync(Path.join(root, relative));
			true;
		} catch (_:haxe.Exception) {
			false;
		};
		if (present) {
			ProjectFiles.requireDirectory(root, relative, "the editor configuration directory", "haxe-typing-and-plan");
		} else {
			CompileServerSession.ensureDirectory(Path.join(root, relative));
		}
	}

	static function editorLines(context:ProjectContext):Array<String> {
		final pack = PluginEditorBuild.editorPackage(context);
		if (PluginEditorBuild.editorModules(context).length == 0) {
			return serverInstead("The editor configuration types the editor package " + pack + " once it has a Haxe module");
		}
		return try {
			hxmlLines(IDE_DEFINE.concat(PluginEditorBuild.ideArguments(context, API, EDITOR_OUTPUT)));
		} catch (failure:CliFailure) {
			serverInstead("The editor configuration of " + pack + " is not available: " + failure.message);
		}
	}

	static function markupLines(context:ProjectContext):Array<String> {
		final pack = PluginMarkupCompiler.packageName(context);
		return try {
			final arguments = PluginMarkupCompiler.ideArguments(context, API, MARKUP_OUTPUT);
			arguments == null ? serverInstead("The markup configuration types the markup package " + pack +
				" once it has a Haxe module") : hxmlLines(IDE_DEFINE.concat(arguments));
		} catch (failure:CliFailure) {
			serverInstead("The markup configuration of " + pack + " is not available: " + failure.message);
		}
	}

	/** A configuration that is the server configuration, for the reason given. */
	static function serverInstead(reason:String):Array<String> {
		return ["# " + reason + ". Until then, it is the server configuration:", SERVER];
	}

	/**
		`arguments` as hxml lines: an option and the value after it on one
		line, as Haxe reads a line that starts with `-`: the option, then the
		rest of the line, which may hold spaces.
	**/
	static function hxmlLines(arguments:Array<String>):Array<String> {
		final lines:Array<String> = [];
		var index = 0;
		while (index < arguments.length) {
			final argument = arguments[index];
			if (StringTools.startsWith(argument, "-")
				&& index + 1 < arguments.length
				&& !StringTools.startsWith(arguments[index + 1], "-")) {
				lines.push(argument + " " + arguments[index + 1]);
				index += 2;
			} else {
				lines.push(argument);
				index++;
			}
		}
		return lines;
	}

	static function writeHxml(root:String, path:String, lines:Array<String>):Void {
		CompileServerSession.writeIfChanged(Path.join(root, path), Buffer.from(HEADER.concat(lines).join("\n") + "\n", "utf8"));
	}

	/**
		`arguments`, which name Haxe libraries and paths relative to `cwd`,
		as the Lix shim `haxe` resolves them there (`haxe --run resolve-args`),
		with every class path made absolute: the same compile for a Haxe that
		runs in another directory, without the Lix scope of `cwd`. Each list is
		resolved once in a wphx process, so `wphx dev` resolves it once.
	**/
	public static function resolveLibraries(haxe:String, cwd:String, arguments:Array<String>):Array<String> {
		final key = haxe + "\n" + cwd + "\n" + arguments.join("\n");
		final known = resolved.get(key);
		if (known != null) {
			return known.copy();
		}
		final result:ChildProcessSpawnSyncResult = ChildProcess.spawnSync(haxe, ["--run", "resolve-args"].concat(arguments), {
			cwd: cwd,
			encoding: "utf8",
			timeout: 60000,
			stdio: ["ignore", "pipe", "pipe"]
		});
		if (result.error != null || result.status != 0) {
			throw new CliFailure("WPHX2001", "the Lix Haxe shim could not resolve the Haxe libraries of " + Path.basename(cwd), 6, "haxe-typing-and-plan",
				null, ["Run `wphx setup`, which installs them."]);
		}
		final lines = [
			for (line in Std.string(result.stdout).split("\n"))
				if (StringTools.trim(line).length > 0) StringTools.replace(line, "\r", "")
		];
		for (index in 0...lines.length - 1) {
			if (["-cp", "-p", "--class-path"].indexOf(lines[index]) >= 0) {
				lines[index + 1] = Path.resolve(cwd, lines[index + 1]);
			}
		}
		resolved.set(key, lines);
		return lines.copy();
	}
}
