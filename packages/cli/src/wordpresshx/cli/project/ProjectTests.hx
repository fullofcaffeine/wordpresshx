package wordpresshx.cli.project;

import js.node.ChildProcess.ChildProcessSpawnSyncOptions;
import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.CliEventStream;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.CliJson;
import wordpresshx.cli.HaxeReport.HaxeError;
import wordpresshx.cli.SourcePosition;
import wordpresshx.cli.TestTarget;

/** Node's `child_process.spawnSync`, typed for the result fields that `wphx test` reads. */
@:jsRequire("child_process")
private extern class TestProcess {
	static function spawnSync(command:String, arguments:Array<String>, options:ChildProcessSpawnSyncOptions):TestProcessResult;
}

/** The part of Node's `module` that `wphx test` reads, which the pinned hxnodejs lacks. */
@:jsRequire("module")
private extern class NodeModule {
	static final builtinModules:Array<String>;
}

private typedef TestProcessResult = {
	final status:Null<Int>;
	final stdout:Null<String>;
	final stderr:Null<String>;
	final error:Null<TestProcessError>;

	/** The signal that ended the process, such as `SIGKILL`. */
	final signal:Null<String>;
}

/** The error spawnSync reports: `ETIMEDOUT`, `ENOBUFS`, or why the process did not start. */
@:native("Error")
private extern class TestProcessError extends js.lib.Error {
	final code:String;
}

/** A failed test on one target: the statement that was running, and the exception's message. */
private typedef TestFailure = {
	final file:String;
	final line:Int;
	final message:String;
}

/** The result of every test on one target, in the order they ran; null for a test that passed. */
private typedef TargetRun = {
	final target:TestTarget;
	final summary:String;
	final failed:Bool;
	final names:Array<String>;
	final failures:Map<String, TestFailure>;
}

/**
	`wphx test`: compile the project's tests with its source and run them on
	each target of `--targets`, the Haxe interpreter when it is not given. The
	test classes are the `*Test.hx` modules of the test roots;
	`wordpresshx.TestRunner` calls their tests, prints one line each and
	`<n> passed, <m> failed`, and writes the results to a file for this class.
	What a test prints is only passed on. Every target runs before a failed test fails the
	command, so that the diagnostic can say where each passed.

	Exit codes follow ADR-016: 5 for a compile error and for any failed,
	missing, stopped or hung test; 6 only when the Haxe compiler or PHP cannot
	start; 7 when the node target has no browser SDK.
**/
class ProjectTests {
	static inline final STAGE = "test";
	static inline final TIMEOUT_MS = 300000;
	static inline final OUTPUT_LIMIT_BYTES = 67108864;

	static inline final TEST_FIX = "Find the test that does not return and fix it.";

	/** The exit status of `wordpresshx.TestRunner` when a test fails or there is none. */
	static inline final RUNNER_FAILED_EXIT = 3;

	static final PACKAGE_SEGMENT = ~/^[a-z_][A-Za-z0-9_]*$/;
	static final CLASS_NAME = ~/^[A-Z][A-Za-z0-9_]*$/;

	public static function run(context:ProjectContext, events:CliEventStream, json:Bool, targets:Array<TestTarget>):Int {
		events.stageStarted(STAGE, CliJson.object([]));
		final classes = inTestStage(() -> testClasses(context));
		final markupArguments = inTestStage(() -> CompilerRunner.serverArguments(context));
		final genes = targets.contains(Node) ? inTestStage(() -> PluginEditorBuild.genesArguments()) : [];
		final invocation = inTestStage(() -> PluginMacroRuntime.prepareTests(context));
		final arguments = PluginMacroRuntime.compilerArguments(invocation).concat(markupArguments);
		for (root in context.bootstrap.sourceRoots.concat(context.bootstrap.testRoots)) {
			arguments.push("-cp");
			arguments.push(root);
		}
		for (argument in [
			"-D",
			"wordpress-hx",
			"-D",
			"wordpress-hx-test-classes=" + classes.join(","),
			"-D",
			"wordpress-hx-test-node=" + nodeNames().join(","),
			"-main",
			"wordpresshx.TestRunner",
			"--macro",
			"wordpresshx.TestExterns.prepare()"
		]) {
			arguments.push(argument);
		}
		final runs:Array<TargetRun> = [];
		try {
			for (target in targets) {
				if (!json && targets.length > 1) {
					NodeGlobals.process().stdout.write(target + ":\n");
				}
				runs.push(runTarget(context, invocation, arguments, genes, target, [for (run in runs) run.target], targets.length > 1, json));
			}
		} catch (failure:CliFailure) {
			PluginMacroRuntime.discard(invocation);
			throw failure;
		}
		PluginMacroRuntime.discard(invocation);
		final summary = runs.length == 1 ? runs[0].summary : [for (run in runs) run.target + ": " + run.summary].join("; ");
		if (Lambda.exists(runs, run -> run.failed)) {
			final errors = failures(runs);
			final message = summary + ": " + [for (error in errors) error.message].join("; ");
			throw new CliFailure("WPHX2003", message, 5, STAGE, null, [
				"Fix the code or the test so that every test returns without throwing" + (runs.length == 1 ? "." : " on each target.")
			], null, errors);
		}
		events.stageCompleted(STAGE, CliJson.object(["reason" => CliJson.text(summary)]));
		return 0;
	}

	/** Compile the tests for one target and run them. The interpreter does both in one process. */
	static function runTarget(context:ProjectContext, invocation:PluginMacroInvocation, common:Array<String>, genes:Array<String>, target:TestTarget,
			before:Array<TestTarget>, several:Bool, json:Bool):TargetRun {
		final directory = Path.join(Fs.realpathSync(Path.dirname(invocation.sourceRoot)), "tests-" + target);
		final resultsPath = directory + "-results.txt";
		final arguments = common.concat(["-D", "wordpress-hx-test-results=" + resultsPath]);
		final compileStep = "the Haxe compile for " + target;
		final testStep = "the tests on " + target;
		final result = switch target {
			case Interp:
				spawn(context, "haxe", arguments.concat(["--interp"]), "the Haxe compile and the tests on interp", TEST_FIX);
			case Php:
				// As the private runtime compile (PluginPrivateRuntimeCompiler.compileStock), without its plugin checks.
				compile(context, invocation, target, before, compileStep, arguments.concat([
					"-php",
					directory,
					"-dce",
					"full",
					"--macro",
					"wordpresshx._internal.ReturnSwitchMacros.nameResults()"
				]));
				// A PHP error goes to stderr, whatever php.ini says, and never between the runner's lines.
				spawn(context, "php", [
					"-d",
					"display_errors=stderr",
					"-d",
					"log_errors=0",
					Path.join(directory, "index.php")
				], testStep, TEST_FIX);
			case Node:
				Fs.mkdirSync(directory, 0x1c0);
				Fs.writeFileSync(Path.join(directory, "package.json"), '{"type": "module", "imports": {"#tests/*": "./*"}}');
				compile(context, invocation, target, before, compileStep,
					genes.concat(arguments).concat(["-js", Path.join(directory, "index.js"), "-dce", "full"]));
				spawn(context, NodeGlobals.process().execPath, [Path.join(directory, "index.js")], testStep, TEST_FIX);
		};
		final output = result.stdout ?? "";
		final errors = result.stderr ?? "";
		final signal = result.signal;
		if (target == Interp && signal == null && result.status != 0 && result.status != RUNNER_FAILED_EXIT) {
			throw haxeError(context, output + errors, errors, invocation.sourceRoot, target, before);
		}
		final finished = Fs.existsSync(resultsPath) && (result.status == 0 || result.status == RUNNER_FAILED_EXIT);
		if (!json) {
			NodeGlobals.process().stdout.write(output);
			if (finished) {
				NodeGlobals.process().stderr.write(errors);
			}
		}
		final on = several ? " on " + target : "";
		if (!finished) {
			final lines = StringTools.trim(output).split("\n");
			final last = lines[lines.length - 1];
			// PHP and Node say on stderr why they stopped, such as a full memory.
			final said = StringTools.trim(errors);
			final reason = signal != null ? "; it was ended by " + signal : said.length > 0 ? "; it said: " + said : last.length > 0 ? "; its last line was: "
				+ last : "";
			throw failedRun("the test run stopped before it finished" + on + reason,
				target == Node ? "A test may not end the process or leave a rejected promise that nothing handles; let it return, or throw to fail." : "A test may not end the process, for example with Sys.exit; let it return, or throw to fail.");
		}
		final names:Array<String> = [];
		final failures:Map<String, TestFailure> = [];
		readResults(Fs.readFileSync(resultsPath).toString("utf8"), names, failures);
		if (names.length == 0) {
			throw failedRun("no tests: a test is a public static function without parameters in a *Test class" + on,
				"Add a public static function without parameters to a *Test class.");
		}
		final failed = Lambda.count(failures);
		return {
			target: target,
			summary: Std.string(names.length - failed) + " passed, " + Std.string(failed) + " failed",
			failed: failed > 0,
			names: names,
			failures: failures
		};
	}

	/** Read the file that `wordpresshx.TestRunner` describes and writes. */
	static function readResults(text:String, names:Array<String>, failures:Map<String, TestFailure>):Void {
		final lines = text.split("\n");
		var index = 0;
		while (index < lines.length && lines[index].length > 0) {
			final fields = lines[index++].split("\t");
			names.push(fields[0]);
			final message:Array<String> = [];
			while (index < lines.length && StringTools.startsWith(lines[index], " ")) {
				message.push(lines[index++].substr(1));
			}
			if (fields.length == 3) {
				final line = Std.parseInt(fields[2]);
				final failure:TestFailure = {file: fields[1], line: line == null ? 0 : line, message: message.join("\n")};
				failures.set(fields[0], failure);
			}
		}
	}

	static function compile(context:ProjectContext, invocation:PluginMacroInvocation, target:TestTarget, before:Array<TestTarget>, step:String,
			arguments:Array<String>):Void {
		final result = spawn(context, "haxe", arguments, step,
			"Run the command again when the machine is less busy, or look for a macro that does not return.");
		final signal = result.signal;
		if (signal != null) {
			throw failedRun(step + " was ended by " + signal, "Run the command again; the system can end a process when memory is short.");
		}
		if (result.status != 0) {
			final errors = result.stderr ?? "";
			throw haxeError(context, (result.stdout ?? "") + errors, errors, invocation.sourceRoot, target, before);
		}
	}

	/** Run one step within the time limit, which each step has for itself; `slowFix` is what to do about a step that is too slow. */
	static function spawn(context:ProjectContext, command:String, arguments:Array<String>, step:String, slowFix:String):TestProcessResult {
		final result = TestProcess.spawnSync(command, arguments, {
			cwd: context.bootstrap.root,
			encoding: "utf8",
			timeout: TIMEOUT_MS,
			maxBuffer: OUTPUT_LIMIT_BYTES,
			stdio: ["ignore", "pipe", "pipe"]
		});
		final error = result.error;
		if (error != null) {
			throw switch error.code {
				case "ETIMEDOUT":
					failedRun(step + " did not finish within 300 s", slowFix);
				case "ENOBUFS":
					failedRun(step + " printed more than 64 MiB", "Print less from the tests.");
				case _ if (command == "php"):
					new CliFailure("WPHX2001", "could not start php", 6, STAGE, null, ["Install PHP 8 or put it on PATH, or leave php out of --targets."]);
				case _:
					new CliFailure("WPHX2001", "could not start the exact Haxe compiler", 6, STAGE, null,
						["Run wphx doctor and restore the project-local Haxe/Lix installation."]);
			};
		}
		return result;
	}

	/**
		One error for each test that failed on a target, at the statement that
		failed there. With several targets, it says where the test passed and
		where it failed. A test that a target does not have, because of an
		`#if` around it, is neither.
	**/
	static function failures(runs:Array<TargetRun>):Array<HaxeError> {
		final names:Array<String> = [];
		for (run in runs) {
			for (name in run.names) {
				if (!names.contains(name)) {
					names.push(name);
				}
			}
		}
		final errors:Array<HaxeError> = [];
		for (name in names) {
			final passed = [
				for (run in runs)
					if (run.names.contains(name) && !run.failures.exists(name)) run.target
			];
			final failed:Array<{targets:Array<TestTarget>, failure:TestFailure}> = [];
			for (run in runs) {
				final failure = run.failures[name];
				if (failure != null) {
					final same = Lambda.find(failed, other -> other.failure.message == failure.message);
					if (same == null) {
						failed.push({targets: [run.target], failure: failure});
					} else {
						same.targets.push(run.target);
					}
				}
			}
			if (failed.length > 0) {
				final first = failed[0].failure;
				final message = runs.length == 1 ? name + ": " + first.message : name
					+ (passed.length == 0 ? " " : " passes on " + listed(passed) + ", but ")
					+ [
						for (group in failed)
							"fails on " + listed(group.targets) + ": " + group.failure.message
					].join("; ");
				errors.push(new HaxeError(new SourcePosition(first.file, first.file, SourceOrigin.Project, first.line, null, first.line), message));
			}
		}
		return errors;
	}

	/** `interp, php and node` */
	static function listed(targets:Array<TestTarget>):String {
		final last = targets[targets.length - 1];
		return targets.length == 1 ? last : targets.slice(0, targets.length - 1).join(", ") + " and " + last;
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

	/** The objects and functions that this Node gives to every program, and its modules as `node:path`. */
	static function nodeNames():Array<String> {
		return js.lib.Object.getOwnPropertyNames(js.Node).concat([for (name in NodeModule.builtinModules) "node:" + name]);
	}

	/** A compile error, or an exception outside a test, such as in a static initializer. */
	static function haxeError(context:ProjectContext, raw:String, stderr:String, apiRoot:String, target:TestTarget, before:Array<TestTarget>):CliFailure {
		final paths = CompilerOutput.paths(context, [CompilerOutput.root(apiRoot, "<wphx-api>", SourceOrigin.Generated)]);
		final redacted = StringTools.trim(CompilerOutput.transcript(context, raw));
		final flag = switch target {
			case Interp: "interp";
			case Php: "php";
			case Node: "js";
		};
		final fix = before.length == 0 ? "Fix the reported Haxe error and rerun the command." : 'Only $target reports this; ${listed(before)} did not. '
			+ 'Put code that $target cannot run between `#if !$flag` and `#end`, or leave $target out of --targets.';
		final fixes = [fix];
		if (target != Php && ~/Unrecognized pattern|pattern variables must be lower-case/.match(redacted)) {
			fixes.push('If the pattern is a static field of an extern, which a test on $target reads through a function, compare it with `==` in an `if`, '
				+ 'or put the code between `#if !$flag` and `#end`.');
		}
		return new CliFailure("WPHX2002", redacted.length == 0 ? "the tests did not compile or stopped before they finished" : redacted, 5, STAGE, null,
			fixes, null, CompilerOutput.errors(paths, stderr, context.bootstrap.root), paths);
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
