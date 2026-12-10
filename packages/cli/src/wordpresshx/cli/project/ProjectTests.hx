package wordpresshx.cli.project;

import js.node.ChildProcess.ChildProcessSpawnSyncOptions;
import wordpresshx.cli.CliEventStream;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.CliJson;
import wordpresshx.cli.NodeGlobals;
import wordpresshx.cli.SourcePosition.SourceOrigin;

/** Node's `child_process.spawnSync`, typed for the result fields that `wphx test` reads. */
@:jsRequire("child_process")
private extern class TestProcess {
	static function spawnSync(command:String, arguments:Array<String>, options:ChildProcessSpawnSyncOptions):TestProcessResult;
}

private typedef TestProcessResult = {
	final status:Null<Int>;
	final stdout:Null<String>;
	final stderr:Null<String>;
	final error:Null<TestProcessError>;
}

/** The error spawnSync reports: `ETIMEDOUT`, `ENOBUFS`, or why the process did not start. */
@:native("Error")
private extern class TestProcessError extends js.lib.Error {
	final code:String;
}

/**
	`wphx test`: compile the project's tests with its source and run them on the
	Haxe interpreter. The test classes are the `*Test.hx` modules of the test
	roots; `wordpresshx.TestRunner` calls their tests and prints one line each,
	then `<n> passed, <m> failed`.

	Exit codes follow ADR-016: 5 for a compile error and for any failed,
	missing, stopped or hung test; 6 only when the Haxe compiler cannot start.
**/
class ProjectTests {
	static inline final STAGE = "test";
	static inline final TIMEOUT_MS = 300000;
	static inline final OUTPUT_LIMIT_BYTES = 67108864;

	/** The exit status of `wordpresshx.TestRunner` when a test fails or there is none. */
	static inline final RUNNER_FAILED_EXIT = 3;

	static final PACKAGE_SEGMENT = ~/^[a-z_][A-Za-z0-9_]*$/;
	static final CLASS_NAME = ~/^[A-Z][A-Za-z0-9_]*$/;
	static final SUMMARY = ~/^([0-9]+) passed, ([0-9]+) failed$/;

	/** How the Haxe interpreter reports a call to a function that has no body in this compile. */
	static final MISSING_BODY = ~/Field index for ([A-Za-z0-9_]+) not found on prototype ([A-Za-z0-9_.]+)/;

	public static function run(context:ProjectContext, events:CliEventStream, json:Bool):Int {
		events.stageStarted(STAGE, CliJson.object([]));
		final classes = inTestStage(() -> testClasses(context));
		final markupArguments = inTestStage(() -> CompilerRunner.serverArguments(context));
		final invocation = inTestStage(() -> PluginMacroRuntime.prepareTests(context));
		final arguments = PluginMacroRuntime.compilerArguments(invocation).concat(markupArguments);
		for (root in context.bootstrap.sourceRoots.concat(context.bootstrap.testRoots)) {
			arguments.push("-cp");
			arguments.push(root);
		}
		final result = TestProcess.spawnSync("haxe", arguments.concat([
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
			maxBuffer: OUTPUT_LIMIT_BYTES,
			stdio: ["ignore", "pipe", "pipe"]
		});
		PluginMacroRuntime.discard(invocation);
		final error = result.error;
		if (error != null) {
			throw switch error.code {
				case "ETIMEDOUT":
					failedRun("the tests did not finish within 300 s", "Find the test that does not return and fix it.");
				case "ENOBUFS":
					failedRun("the tests printed more than 64 MiB", "Print less from the tests.");
				case _:
					new CliFailure("WPHX2001", "could not start the exact Haxe compiler", 6, STAGE, null,
						["Run wphx doctor and restore the project-local Haxe/Lix installation."]);
			};
		}
		final output = result.stdout == null ? "" : result.stdout;
		final errors = result.stderr == null ? "" : result.stderr;
		if (result.status != 0 && result.status != RUNNER_FAILED_EXIT) {
			throw haxeError(context, output + errors, errors, invocation.sourceRoot);
		}
		if (!json) {
			NodeGlobals.process().stdout.write(output);
			NodeGlobals.process().stderr.write(errors);
		}
		final lines = StringTools.trim(output).split("\n");
		final last = lines[lines.length - 1];
		final summarized = SUMMARY.match(last);
		final passed = summarized ? Std.parseInt(SUMMARY.matched(1)) : null;
		final failed = summarized ? Std.parseInt(SUMMARY.matched(2)) : null;
		if (passed == null || failed == null || (result.status == 0) != (passed > 0 && failed == 0)) {
			throw failedRun("the test run stopped before it finished" + (last.length == 0 ? "" : "; its last line was: " + last),
				"A test may not end the process, for example with Sys.exit; let it return, or throw to fail.");
		}
		if (result.status == RUNNER_FAILED_EXIT) {
			if (passed + failed == 0) {
				throw failedRun("no tests: a test is a public static function without parameters in a *Test class",
					"Add a public static function without parameters to a *Test class.");
			}
			final names = [for (line in lines) if (StringTools.startsWith(line, "✗ ")) line.substr(2)];
			throw failedRun(last + ": " + names.join("; "), "Fix the code or the test so that every test returns without throwing.");
		}
		events.stageCompleted(STAGE, CliJson.object(["reason" => CliJson.text(last)]));
		return 0;
	}

	/** `test/recipe/cards/SiteTest.hx` names the class `recipe.cards.SiteTest`. */
	static function testClasses(context:ProjectContext):Array<String> {
		// The markup package compiles only through reflaxe.php; the stock compile keeps its signatures alone.
		final markupPackage = PluginMarkupCompiler.sourceRoot(context) == null ? null : PluginMarkupCompiler.packageName(context);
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
				final qualified = segments.concat([className]).join(".");
				if (markupPackage != null && StringTools.startsWith(qualified, markupPackage + ".")) {
					throw new CliFailure("WPHX2004",
						"a test class may not be in the markup package "
						+ markupPackage
						+ ", which only reflaxe.php compiles: "
						+ path, 5, STAGE, path, [
							"Move the test to a package outside the markup package; check server HXX output in WordPress instead."
						]);
				}
				classes.push(qualified);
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

	/** A compile error, or an exception outside a test, such as in a static initializer. */
	static function haxeError(context:ProjectContext, raw:String, stderr:String, apiRoot:String):CliFailure {
		final paths = CompilerOutput.paths(context, [CompilerOutput.root(apiRoot, "<wphx-api>", SourceOrigin.Generated)]);
		final redacted = StringTools.trim(CompilerOutput.transcript(context, raw));
		if (MISSING_BODY.match(redacted)) {
			return new CliFailure("WPHX2002",
				"the tests call "
				+ MISSING_BODY.matched(2)
				+ "."
				+ MISSING_BODY.matched(1)
				+ ", which has no body on the Haxe interpreter; only the PHP build implements it",
				5, STAGE, null, [
					"Test only code that runs without WordPress and PHP; check this call in WordPress instead."
				]);
		}
		return new CliFailure("WPHX2002", redacted.length == 0 ? "the tests did not compile or stopped before they finished" : redacted, 5, STAGE, null,
			["Fix the reported Haxe error and rerun the command."], null, CompilerOutput.errors(paths, stderr, context.bootstrap.root), paths);
	}

	static function failedRun(message:String, remediation:String):CliFailure {
		return new CliFailure("WPHX2003", message, 5, STAGE, null, [remediation]);
	}

	/** Report a preparation failure under the `test` stage that it stops. */
	static function inTestStage<T>(prepare:() -> T):T {
		try {
			return prepare();
		} catch (failure:CliFailure) {
			throw new CliFailure(failure.code, failure.message, failure.exitCode, STAGE, failure.relativePath, failure.remediations, null,
				failure.compilerErrors, failure.paths);
		}
	}
}
