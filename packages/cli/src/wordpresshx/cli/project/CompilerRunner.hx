package wordpresshx.cli.project;

import js.node.ChildProcess;
import js.node.ChildProcess.ChildProcessSpawnSyncResult;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.project.PluginEditorBuild.PluginEditorBlock;
import wordpresshx.cli.project.PluginEditorBuild.PluginEditorCompilation;
import wordpresshx.cli.scaffold.ScaffoldProjection;
import wordpresshx.plan.PluginPlan;

/** Direct, bounded Haxe typing for build/check; SDK-044 alone owns --wait. **/
class CompilerRunner {
	public static function typeProject(context:ProjectContext):Void {
		ScaffoldProjection.validate(context);
		validateBootstrap(context);
		compile(context, [".wphx/bootstrap/project.hxml"]);
	}

	public static function typeProjectWithServer(context:ProjectContext, port:Int):Void {
		ScaffoldProjection.validate(context);
		validateBootstrap(context);
		compile(context, ["--connect", Std.string(port), ".wphx/bootstrap/project.hxml"]);
	}

	public static function probeServer(context:ProjectContext, port:Int):Bool {
		final result:ChildProcessSpawnSyncResult = ChildProcess.spawnSync("haxe", ["--connect", Std.string(port), "-version"], {
			cwd: context.bootstrap.root,
			encoding: "utf8",
			timeout: 1000,
			stdio: ["ignore", "pipe", "pipe"]
		});
		return result.error == null && result.status == 0;
	}

	static function validateBootstrap(context:ProjectContext):Void {
		final hxmlPath = ".wphx/bootstrap/project.hxml";
		final hxml = ProjectFiles.read(context.bootstrap.root, hxmlPath, "Haxe bootstrap").toString("utf8");
		if (hxml.split("\n").map(StringTools.trim).indexOf("--no-output") < 0) {
			throw new CliFailure("WPHX2000", "foundation project.hxml must use --no-output; emitters write only to private stages", 6, "haxe-typing-and-plan",
				hxmlPath, [
					"Regenerate .wphx/bootstrap/project.hxml with the exact CLI instead of adding a live output flag."
				]);
		}
		for (line in hxml.split("\n").map(StringTools.trim)) {
			if (StringTools.startsWith(line, "-D wordpress-hx-") || StringTools.startsWith(line, "--define wordpress-hx-")) {
				throw new CliFailure("WPHX2000", "project HXML may not override reserved WordPressHx compiler inputs", 6, "haxe-typing-and-plan", hxmlPath,
					["Regenerate the CLI-owned Haxe bootstrap from the project authority."]);
			}
		}
	}

	static function compile(context:ProjectContext, baseArguments:Array<String>):Void {
		final hxmlPath = ".wphx/bootstrap/project.hxml";
		PluginCompilationRegistry.clear(context.bootstrap.root);
		// The editor entry is browser Haxe: Genes types it in the same stage. It comes
		// first because a dynamic block names its render function there, and the stock
		// compile records the settings that function takes in the plugin plan.
		//
		// Only a plugin has an editor entry, but whether the project declares a
		// plugin is known only from the stock compile's plan. So an editor failure
		// waits: a site project's `editor/Editor.hx` is ordinary project code, which
		// Genes may not type, and the failure is dropped when no plan is written.
		final editorEntry = PluginEditorBuild.entryClass(context);
		var editor:Null<PluginEditorCompilation> = null;
		var editorFailure:Null<CliFailure> = null;
		if (editorEntry != null) {
			try {
				editor = PluginEditorBuild.compile(context, editorEntry);
				PluginCompilationRegistry.putEditor(context.bootstrap.root, editor);
			} catch (failure:CliFailure) {
				editorFailure = failure;
			}
		}
		try {
			final plan = typePlugin(context, baseArguments, editor == null ? [] : editor.blocks, hxmlPath);
			if (plan == null) {
				PluginCompilationRegistry.discardEditor(context.bootstrap.root);
				return;
			}
			if (editorFailure != null) {
				throw editorFailure;
			}
			PluginCompilationRegistry.put(context.bootstrap.root, plan);
			// The markup package is server HXX: reflaxe.php types and compiles it in the
			// same stage, and checks every hook callback and render function it serves.
			final markup = PluginMarkupCompiler.compile(context, plan, editor == null ? [] : editor.blocks);
			if (markup != null) {
				PluginCompilationRegistry.putMarkup(context.bootstrap.root, markup);
			}
		} catch (failure:haxe.Exception) {
			PluginCompilationRegistry.discardEditor(context.bootstrap.root);
			throw failure;
		}
	}

	/** The stock typing compile; returns the plugin plan, or null for a project that declares no plugin. */
	static function typePlugin(context:ProjectContext, baseArguments:Array<String>, blocks:Array<PluginEditorBlock>, hxmlPath:String):Null<PluginPlan> {
		final markupArguments = PluginMarkupCompiler.stockArguments(context);
		final renders = [
			for (block in blocks)
				if (block.render != null) PluginMarkupCompiler.renderEntry(block)
		];
		final renderArguments = renders.length == 0 ? [] : ["-D", "wordpress-hx-block-renders=" + renders.join(";")];
		final invocation = PluginMacroRuntime.prepare(context);
		final arguments = PluginMacroRuntime.compilerArguments(invocation)
			.concat(markupArguments)
			.concat(renderArguments)
			.concat(baseArguments);
		final result:ChildProcessSpawnSyncResult = ChildProcess.spawnSync("haxe", arguments, {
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
		if (result.status != 0) {
			PluginMacroRuntime.discard(invocation);
			final raw = Std.string(result.stderr);
			final redacted = StringTools.replace(raw, context.bootstrap.root + "/", "");
			final message = StringTools.trim(redacted).length == 0 ? "Haxe typing failed" : StringTools.trim(redacted);
			throw new CliFailure("WPHX2002", message, 6, "haxe-typing-and-plan", hxmlPath, ["Fix the reported Haxe source error and rerun the command."]);
		}
		return PluginMacroRuntime.finish(invocation, context);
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
