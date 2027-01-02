package wordpresshx.cli.project;

import js.node.ChildProcess;
import js.node.ChildProcess.ChildProcessSpawnSyncOptions;
import js.node.ChildProcess.ChildProcessSpawnSyncResult;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.scaffold.ScaffoldProjection;
import wordpresshx.plan.PluginPlan;
import wordpresshx.cli.SourcePosition.SourceOrigin;

/** Only the selected compile contributes warnings when dev falls back to a direct build. */
private typedef TypingResult = {
	final plan:Null<PluginPlan>;
	final warnings:Array<CliFailure>;
}

/** Direct, bounded Haxe typing for build/check; SDK-044 alone owns --wait. **/
class CompilerRunner {
	/** The project's typing compile, below its root. */
	public static inline final HXML_PATH = ".wphx/bootstrap/project.hxml";

	public static function typeProject(context:ProjectContext):Array<CliFailure> {
		return compile(context, null);
	}

	/** Whether the server on `port` answers `haxe` within `timeout` milliseconds; a server that is gone fails at once. */
	public static function probeServer(context:ProjectContext, haxe:String, port:Int, timeout:Int):Bool {
		return serverVersion(context, haxe, port, timeout) != null;
	}

	/**
		The Haxe version of the server on `port`, asked through `haxe` within
		`timeout` milliseconds, or null when the server is not reachable. Only a
		reply shaped like a version counts: the Lix shim prints a failure to
		connect as plain text and still exits with status 0.
	**/
	public static function serverVersion(context:ProjectContext, haxe:String, port:Int, timeout:Int):Null<String> {
		return versionOf(askVersion(context, haxe, port, timeout));
	}

	/** Ask the server on `port` for its version (`serverVersion`); the caller can see a signal that ended the question. */
	public static function askVersion(context:ProjectContext, haxe:String, port:Int, timeout:Int):ChildProcessSpawnSyncResult {
		return ChildProcess.spawnSync(haxe, ["--connect", Std.string(port), "-version"], {
			cwd: context.bootstrap.root,
			encoding: "utf8",
			timeout: timeout,
			stdio: ["ignore", "pipe", "pipe"]
		});
	}

	/** The version in the answer to `askVersion`, or null. */
	public static function versionOf(result:ChildProcessSpawnSyncResult):Null<String> {
		if (result.error != null || result.status != 0) {
			return null;
		}
		final reply = StringTools.trim(Std.string(result.stdout) + Std.string(result.stderr));
		return ~/^[0-9]+\.[0-9]+\.[0-9]+([-+][0-9A-Za-z.+-]+)?$/.match(reply) ? reply : null;
	}

	static function validateBootstrap(context:ProjectContext):Void {
		final hxmlPath = ".wphx/bootstrap/project.hxml";
		final hxml = ProjectFiles.read(context.bootstrap.root, hxmlPath, "Haxe bootstrap").toString("utf8");
		if (hxml.split("\n").map(StringTools.trim).indexOf("--no-output") < 0) {
			throw new CliFailure("WPHX2000", "foundation project.hxml must use --no-output; emitters write only to private stages", 5, "haxe-typing-and-plan",
				hxmlPath, [
					"Regenerate .wphx/bootstrap/project.hxml with the exact CLI instead of adding a live output flag."
				]);
		}
		for (line in hxml.split("\n").map(StringTools.trim)) {
			if (StringTools.startsWith(line, "-D wordpress-hx-") || StringTools.startsWith(line, "--define wordpress-hx-")) {
				throw new CliFailure("WPHX2000", "project HXML may not override reserved WordPressHx compiler inputs", 5, "haxe-typing-and-plan", hxmlPath,
					["Regenerate the CLI-owned Haxe bootstrap from the project authority."]);
			}
		}
	}

	/**
		Type the project directly or through the session shared with the settings
		and private PHP compiles. Only the stock Haxe result can contradict a
		server typing error. Report that success before reading the plan or
		compiling the editor and markup, which can fail independently.
	**/
	public static function compile(context:ProjectContext, session:Null<CompileServerSession>, ?onTyped:Void->Void):Array<CliFailure> {
		ScaffoldProjection.validate(context);
		validateBootstrap(context);
		final hxmlPath = HXML_PATH;
		PluginCompilationRegistry.clear(context.bootstrap.root);
		final baseArguments = session == null ? [hxmlPath] : session.connect().concat([hxmlPath]);
		if (session != null) {
			PluginCompilationRegistry.putServer(context.bootstrap.root, session);
		}
		final typed = typePlugin(context, session, baseArguments, hxmlPath, onTyped);
		final plan = typed.plan;
		if (plan == null) {
			final theme = PluginCompilationRegistry.theme(context.bootstrap.root);
			if (theme != null) {
				// A theme's templates are server HXX: reflaxe.php types, compiles and checks them in the same stage.
				PluginCompilationRegistry.putMarkup(context.bootstrap.root, PluginMarkupCompiler.compileTheme(context, theme));
			}
			return typed.warnings;
		}
		PluginCompilationRegistry.put(context.bootstrap.root, plan);
		// The blocks and editor entries are browser Haxe: Genes types them, as the entry
		// point declares them, in the same stage.
		if (plan.blocks.length > 0 || plan.editor.length > 0) {
			PluginCompilationRegistry.putEditor(context.bootstrap.root, PluginEditorBuild.compile(context, plan, session));
		}
		try {
			// The markup package is server HXX: reflaxe.php types and compiles it in the
			// same stage, and checks every hook callback and render function it serves.
			final markup = PluginMarkupCompiler.compile(context, plan);
			if (markup != null) {
				PluginCompilationRegistry.putMarkup(context.bootstrap.root, markup);
			}
		} catch (failure:haxe.Exception) {
			PluginCompilationRegistry.discardEditor(context.bootstrap.root);
			throw failure;
		}
		return typed.warnings;
	}

	/**
		The arguments of every server compile of the project: the markup
		package as signatures (`WordPress.markupLane`) and, for a project with
		an editor package (a plugin's block views), that package as stubs
		(`WordPress.stubPackage`): browser code that only the editor compile
		types. A project without one, such as a site, gets no stubs.
	**/
	public static function serverArguments(context:ProjectContext):Array<String> {
		final stubs = PluginEditorBuild.editorModules(context).length == 0 ? [] : [
			"--macro",
			"wordpresshx.WordPress.stubPackage('" + PluginEditorBuild.editorPackage(context) + "')"
		];
		return PluginMarkupCompiler.stockArguments(context).concat(stubs);
	}

	/** The stock typing compile. A project with no plugin still has a typing result. */
	static function typePlugin(context:ProjectContext, session:Null<CompileServerSession>, baseArguments:Array<String>, hxmlPath:String,
			onTyped:Null<Void->Void>):TypingResult {
		final invocation = session == null ? PluginMacroRuntime.prepare(context) : PluginMacroRuntime.prepareServer(context, session);
		final arguments = PluginMacroRuntime.compilerArguments(invocation).concat(serverArguments(context)).concat(baseArguments);
		final result:ChildProcessSpawnSyncResult = ChildProcess.spawnSync(session == null ? "haxe" : session.haxe, arguments, {
			cwd: context.bootstrap.root,
			encoding: "utf8",
			timeout: 120000,
			stdio: ["ignore", "pipe", "pipe"]
		});
		if (result.error != null) {
			PluginMacroRuntime.discard(invocation);
			throw new CliFailure("WPHX2001", "could not start the exact Haxe compiler", 6, "haxe-typing-and-plan", hxmlPath,
				["Run wphx doctor and restore the project-local Haxe/Lix installation."]);
		}
		final interruption = CompileInterrupted.signalOf(result);
		if (interruption != null) {
			PluginMacroRuntime.discard(invocation);
			throw new CompileInterrupted("the typing compile", interruption, "haxe-typing-and-plan");
		}
		final raw = Std.string(result.stderr);
		function compilePaths() {
			return CompilerOutput.paths(context, [CompilerOutput.root(invocation.sourceRoot, "<wphx-api>", SourceOrigin.Generated)]);
		}
		if (result.status != 0) {
			final paths = compilePaths();
			final errors = CompilerOutput.errors(paths, raw, context.bootstrap.root);
			final redacted = StringTools.trim(CompilerOutput.transcript(context, raw));
			PluginMacroRuntime.discard(invocation);
			final message = redacted.length == 0 ? "Haxe typing failed" : redacted;
			final failure = new CliFailure("WPHX2002", message, 5, "haxe-typing-and-plan", null, CompilerOutput.fixes(raw), null, errors, paths);
			// Only the server's Haxe compile failing is marked: wphx dev checks it with a direct compile after reporting it
			// (DirectTypingCheck), which compares Haxe's result, not the plan reader's or the session's.
			throw session == null ? failure : new ServerTypingFailure(failure);
		}
		if (onTyped != null) {
			try {
				onTyped();
			} catch (failure:haxe.Exception) {
				PluginMacroRuntime.discard(invocation);
				throw failure;
			}
		}
		final warnings = raw.length == 0 ? [] : CompilerOutput.projectWarnings(compilePaths(), raw, context.bootstrap.root);
		return {plan: PluginMacroRuntime.finish(invocation, context), warnings: warnings};
	}

	/**
		One Haxe compile run in `cwd`: through the session's compile server for
		this `kind` of compile when `session` is given, else directly.
		`output` is what a complete compile leaves, and `clean` removes what an
		earlier or broken one left (`RequestServers.run`).
	**/
	public static function compileHaxe(session:Null<CompileServerSession>, kind:String, arguments:Array<String>, cwd:String, timeout:Int, output:String,
			clean:Void->Void):ChildProcessSpawnSyncResult {
		final options:ChildProcessSpawnSyncOptions = {
			cwd: cwd,
			encoding: "utf8",
			timeout: timeout,
			stdio: ["ignore", "pipe", "pipe"]
		};
		// A direct compile needs the environment that the Lix shim gives its binary, so it never runs `session.haxe`.
		final result = session == null ? ChildProcess.spawnSync("haxe", arguments,
			options) : session.requests.run(kind, session.haxe, "haxe", arguments, options, output, clean);
		CompileInterrupted.check(result, "a Haxe compile of this build", "haxe-typing-and-plan");
		return result;
	}

	public static function version(command:String):Null<String> {
		final result:ChildProcessSpawnSyncResult = ChildProcess.spawnSync(command, ["--version"], {
			encoding: "utf8",
			timeout: 10000,
			stdio: ["ignore", "pipe", "pipe"]
		});
		if (result.error != null || result.status != 0) {
			return null;
		}
		final stdout = StringTools.trim(Std.string(result.stdout));
		return stdout.length == 0 ? StringTools.trim(Std.string(result.stderr)) : stdout;
	}
}
