package wordpresshx.cli.project;

import js.node.ChildProcess;
import js.node.ChildProcess.ChildProcessSpawnSyncResult;
import wordpresshx.cli.CliEventStream;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.CliJson;
import wordpresshx.cli.NodeGlobals;

/**
	`wphx test`: compile the project's tests with its source and run them on the
	Haxe interpreter. The test classes are the `*Test.hx` modules of the test
	roots; `wordpresshx.TestRunner` calls their tests and prints one line each.
**/
class ProjectTests {
	static inline final STAGE = "test";
	static inline final TIMEOUT_MS = 300000;

	/** The exit status of `wordpresshx.TestRunner` when a test fails or there is none. */
	static inline final RUNNER_FAILED_EXIT = 3;

	static final PACKAGE_SEGMENT = ~/^[a-z_][A-Za-z0-9_]*$/;
	static final CLASS_NAME = ~/^[A-Z][A-Za-z0-9_]*$/;

	public static function run(context:ProjectContext, events:CliEventStream, json:Bool):Int {
		events.stageStarted(STAGE, CliJson.object([]));
		final classes = testClasses(context);
		final invocation = PluginMacroRuntime.prepareTests(context);
		final arguments = PluginMacroRuntime.compilerArguments(invocation).concat(PluginMarkupCompiler.stockArguments(context));
		for (root in context.bootstrap.sourceRoots.concat(context.bootstrap.testRoots)) {
			arguments.push("-cp");
			arguments.push(root);
		}
		final result:ChildProcessSpawnSyncResult = ChildProcess.spawnSync("haxe", arguments.concat([
			"-D",
			"wordpress-hx",
			"-D",
			"wordpress-hx-test-classes=" + classes.join(","),
			"-main",
			"wordpresshx.TestRunner",
			"--interp"
		]), {
			cwd: context.bootstrap.root,
			encoding: "utf8",
			timeout: TIMEOUT_MS,
			stdio: ["ignore", "pipe", "pipe"]
		});
		PluginMacroRuntime.discard(invocation);
		if (result.error != null) {
			final timedOut = result.signal != null;
			throw new CliFailure("WPHX2001", timedOut ? "the tests did not finish within 300 s" : "could not start the exact Haxe compiler", 6, STAGE, null, [
				timedOut ? "Find the test that does not return and fix it." : "Run wphx doctor and restore the project-local Haxe/Lix installation."
			]);
		}
		final output = Std.string(result.stdout);
		if (result.status != 0 && result.status != RUNNER_FAILED_EXIT) {
			final redacted = StringTools.trim(StringTools.replace(output + Std.string(result.stderr), context.bootstrap.root + "/", ""));
			throw new CliFailure("WPHX2002", redacted.length == 0 ? "the tests did not compile or stopped before they finished" : redacted, 6, STAGE, null,
				["Fix the reported Haxe source error and rerun the command."]);
		}
		if (!json) {
			NodeGlobals.process().stdout.write(output);
		}
		final lines = StringTools.trim(output).split("\n");
		final summary = lines[lines.length - 1];
		if (result.status == RUNNER_FAILED_EXIT) {
			final failed = [for (line in lines) if (StringTools.startsWith(line, "✗ ")) line.substr(2)];
			final remediation = failed.length == 0 ? "Add a public static function without parameters to a *Test class." : "Fix the code or the test so that every test returns without throwing.";
			throw new CliFailure("WPHX2003", failed.length == 0 ? summary : summary + ": " + failed.join("; "), 5, STAGE, null, [remediation]);
		}
		events.stageCompleted(STAGE, CliJson.object(["reason" => CliJson.text(summary)]));
		return 0;
	}

	/** `test/recipe/cards/SiteTest.hx` names the class `recipe.cards.SiteTest`. */
	static function testClasses(context:ProjectContext):Array<String> {
		final classes:Array<String> = [];
		for (root in context.bootstrap.testRoots) {
			for (path in ProjectFiles.discover(context.bootstrap.root, root, [".hx"], "test root")) {
				if (!StringTools.endsWith(path, "Test.hx")) {
					continue;
				}
				final segments = path.substring(root.length + 1, path.length - ".hx".length).split("/");
				final className = segments.pop();
				if (className == null
					|| !CLASS_NAME.match(className)
					|| !Lambda.foreach(segments, segment -> PACKAGE_SEGMENT.match(segment))) {
					throw new CliFailure("WPHX2004", "a test module path is not a Haxe package and class name: " + path, 5, STAGE, path, [
						"Name each test module <package path>/<Name>Test.hx, with lowercase package directories."
					]);
				}
				classes.push(segments.concat([className]).join("."));
			}
		}
		if (classes.length == 0) {
			throw new CliFailure("WPHX2004", "the test roots (" + context.bootstrap.testRoots.join(", ") + ") contain no *Test.hx module", 5, STAGE, null, [
				"Add a test class, for example test/<package>/SiteTest.hx with a public static function that throws when its check fails."
			]);
		}
		classes.sort(ProjectJson.compareText);
		return classes;
	}
}
