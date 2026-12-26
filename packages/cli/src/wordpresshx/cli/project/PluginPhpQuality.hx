package wordpresshx.cli.project;

import haxe.DynamicAccess;
import haxe.Exception;
import haxe.Resource;
import js.lib.Error;
import js.node.Buffer;
import js.node.ChildProcess;
import js.node.ChildProcess.ChildProcessSpawnSyncOptions;
import js.node.ChildProcess.ChildProcessSpawnSyncResult;
import js.node.Crypto;
import js.node.Fs;
import js.node.Os;
import js.node.Path;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.Content;
import wordpresshx.cli.NodeGlobals;
import wordpresshx.cli.closedjson.JsonValue;
import wordpresshx.cli.project.DeferredPhpQuality.DeferredPhpQualityOutcome;
import wordpresshx.cli.project.DeferredPhpQuality.DeferredPhpQualityRun;
import wordpresshx.cli.project.ProjectJson as OwnershipJson;
import wordpresshx.cli.scaffold.ScaffoldJson;

/** Run the pinned generated-PHP gate without project-authored PHP configuration. */
class PluginPhpQuality {
	/** The start of its temporary directories' names (PrivateTemporaryDirectory). */
	public static inline final TEMPORARY_PREFIX = "wordpresshx-plugin-quality-";

	static inline final TOOL_DIRECTORY = "php-quality";
	static inline final POLICY_ID = "wp70-release-generated-php-v1";
	static inline final RECEIPT_SCHEMA = "wordpress-hx.php-quality-run.v1";
	static inline final REPORT_SCHEMA = "wordpress-hx.php-quality-report.v1";
	static inline final WORDPRESS_STUBS_SHA256 = "1fa69deee70f8a1be7e3a0498327ca16e36ee2b5c243a5b2ab1926bec456fd44";
	static inline final REUSE_SCHEMA = "wordpress-hx.php-quality-reuse.v1";
	static inline final REUSE_FILE = "php-quality-reuse.json";
	static inline final EXTERN_DIRECTORY = "extern-php";

	/** How run.php starts the findings about the private runtime, which holds the author's compiled code. */
	static inline final PRIVATE_FINDINGS = "PHPStan private level 0 failed: ";

	static inline final REUSE_MAX_BYTES = 65536;

	/** The gate's cache below the state root's runtime directory (see `cacheDirectory`). */
	static inline final CACHE_DIRECTORY = "php-quality";

	/**
		How long the gate may run, in seconds, unless WPHX_PHP_QUALITY_TIMEOUT
		says otherwise. A cold run (no PHPStan cache yet) of the first-vertical
		example took 130 s on a macOS host at load average 36; the earlier
		limit of 120 s stopped such runs (sdk-plan.6.23).
	**/
	static inline final DEFAULT_TIMEOUT_SECONDS = 600;

	static inline final TIMEOUT_VARIABLE = "WPHX_PHP_QUALITY_TIMEOUT";
	static inline final MAXIMUM_TIMEOUT_SECONDS = 86400;

	/** The exit status of run.php when a tool stopped before it judged the PHP (its NO_VERDICT_STATUS). */
	static inline final NO_VERDICT_STATUS = 7;

	/** The digest of the running wphx's JavaScript, computed once per process (see wphxDigest). */
	static var runningWphxSha256:Null<String> = null;

	/**
		Run the pinned PHP quality gate on the emitted plugin, or reuse the last
		passing result when nothing it depends on has changed.

		After a build publishes, `remember` stores the passing receipt with a key
		made of the staged files' paths and SHA-256s, the custom capabilities, the
		policy and Composer lock digests, the installed Composer tool graph, what
		the `php` on the PATH reports about itself (PhpRuntimeProbe) and the
		running wphx's JavaScript. A later build, check or `wphx dev` generation whose key is identical
		decodes and validates that receipt again instead of running the tools.
		Anything else (a changed key, a missing, unreadable or malformed record,
		or a receipt that no longer fits the emission) runs the gate. Failing
		runs are never stored.

		The record lives in the project's state root and is trusted like the
		project's other files: whoever can write it can also change the Haxe
		code, macros included, that the build runs. It is not part of the
		plugin, and the managed .gitignore keeps it out of Git.

		With `useCache` (a build that may publish, not `check` or a dry run,
		which write nothing in the project), the gate keeps PHPStan's caches in
		the project's state root (`cacheDirectory`). The gate stops after the
		time limit (`timeoutSeconds`) and then fails with WPHX3402.
	**/
	public static function validate(context:ProjectContext, emission:PluginEmission, useCache:Bool):PluginPhpQualityResult {
		final gate = prepareGate(context, emission);
		lint(context, handWritten(emission), gate.toolRoot);
		final reused = reusedResult(context, emission, gate);
		if (reused != null) {
			return reused;
		}
		lintExternPhp(context, emission, gate.toolRoot);
		final temporaryRoot = PrivateTemporaryDirectory.create(TEMPORARY_PREFIX);
		try {
			final pluginRoot = stage(temporaryRoot, emission);
			final result = GateProcess.spawnSync("php", runArguments(context, emission, gate, temporaryRoot, pluginRoot, useCache), {
				cwd: gate.toolRoot,
				encoding: "utf8",
				timeout: gate.timeoutSeconds * 1000,
				stdio: ["ignore", "pipe", "pipe"]
			});
			final error = result.error;
			if (error != null && error.code == "ETIMEDOUT") {
				// check and dry runs never publish; a build that may publish says that it did not.
				throw timedOut(gate.timeoutSeconds, useCache ? "Nothing was published." : null);
			}
			final stdout = result.stdout == null ? "" : result.stdout;
			final stderr = result.stderr == null ? "" : result.stderr;
			if (error == null && result.status == NO_VERDICT_STATUS) {
				throw noVerdict(stderr, useCache ? "Nothing was published." : null, context, gate.toolRoot, temporaryRoot);
			}
			if (error != null || result.status != 0) {
				final transcript = StringTools.trim(stderr + "\n" + stdout);
				throw findingFailure(transcript, emission, context, gate.toolRoot, temporaryRoot);
			}
			if (StringTools.trim(stderr).length != 0) {
				throw qualityFailure("the pinned PHP quality process wrote an unexpected error transcript", context, gate.toolRoot, temporaryRoot);
			}
			final passed = passedResult(stdout, emission, gate);
			removeTemporary(temporaryRoot);
			return passed;
		} catch (failure:CliFailure) {
			removeTemporary(temporaryRoot);
			throw failure;
		} catch (failure:Exception) {
			removeTemporary(temporaryRoot);
			throw qualityFailure(failure.message, context, gate.toolRoot, temporaryRoot);
		} catch (failure:Error) {
			removeTemporary(temporaryRoot);
			throw qualityFailure(failure.message, context, gate.toolRoot, temporaryRoot);
		}
	}

	/**
		The PHP quality step of a `wphx dev` build. A stored passing result for
		the same PHP is reused as in `validate`. Otherwise each PHP file that
		differs from the live generation (every PHP file when nothing is live)
		must pass `php -l`, run with the same `php` on the PATH that runs the
		gate; a syntax error fails the build with WPHX3400 and nothing is
		published. The full gate (formatter, WPCS, PHP compatibility, PHPStan,
		symbols and autoload) then runs after publication (`startDeferred`), so
		the build does not wait for it. The live generation's owned bytes are
		checked against its manifest first (WPHX1032 when they differ).
	**/
	public static function planForDevelopment(context:ProjectContext, emission:PluginEmission):PluginPhpQualityPlan {
		final gate = prepareGate(context, emission);
		final reused = reusedResult(context, emission, gate);
		if (reused != null) {
			return Checked(reused);
		}
		final live = OwnershipPreflight.inspect(context);
		final liveFiles = new Map<String, String>();
		if (live != null) {
			for (file in live.files) {
				liveFiles.set(file.path, file.contentSha256);
			}
		}
		final prefix = PluginBuildPublisher.pluginPrefix(context, emission.slug);
		final changed = [
			for (file in emission.files)
				if (file.lane.inQualityGate()
					&& StringTools.endsWith(file.relativePath, ".php")
					&& liveFiles.get(prefix + file.relativePath) != file.sha256) file
		];
		lint(context, changed, gate.toolRoot);
		lintExternPhp(context, emission, gate.toolRoot);
		return Deferred(new DeferredPhpQuality(emission, gate, stageIdentity(emission), changed.length));
	}

	/**
		Run the full gate of `deferred` in the background and call `done` with
		its verdict, unless the returned run is cancelled first: a cancelled run
		stops its PHP processes and never calls `done`. A run that does not
		finish within the gate's time limit is stopped and reported as
		unfinished (WPHX3402). The run uses the project's gate cache, as a
		build does.
	**/
	public static function startDeferred(context:ProjectContext, deferred:DeferredPhpQuality, done:DeferredPhpQualityOutcome->Void):DeferredPhpQualityRun {
		final gate = deferred.gate;
		final emission = deferred.emission;
		final temporaryRoot = PrivateTemporaryDirectory.create(TEMPORARY_PREFIX);
		final pluginRoot = stage(temporaryRoot, emission);
		// run.php and the tools it starts create their own temporary files (a formatter copy of the PHP, the PHPStan
		// autoloader, PHPCS caches) below TMPDIR; pointing it into this run's private directory removes them with it, also
		// when a run is cancelled or stopped before run.php cleans up.
		final environment = new DynamicAccess<String>();
		for (name => value in NodeGlobals.process().env) {
			environment.set(name, value);
		}
		for (name in ["TMPDIR", "TMP", "TEMP"]) {
			environment.set(name, temporaryRoot);
		}
		final run = new DeferredPhpQualityRun(ChildProcess.spawn("php", runArguments(context, emission, gate, temporaryRoot, pluginRoot, true), {
			cwd: gate.toolRoot,
			env: environment,
			// Its own process group, so that a cancelled run stops the PHP tools that run.php starts too.
			detached: NodeGlobals.process().platform != "win32",
			stdio: ["ignore", "pipe", "pipe"]
		}), deferred.stage, gate.timeoutSeconds * 1000);
		run.cleanup = () -> removeTemporary(temporaryRoot);
		run.finished = (status, stdout, stderr, startError) -> {
			if (run.timedOut) {
				done(Unfinished(timedOut(gate.timeoutSeconds, "The published plugin stays live.")));
				return;
			}
			if (startError != null) {
				done(Unfinished(unfinished("could not start `php` from PATH to run the PHP quality gate (" + startError + ")")));
				return;
			}
			if (status == null) {
				done(Unfinished(unfinished("the PHP quality process was stopped by a signal before it finished")));
				return;
			}
			if (status == NO_VERDICT_STATUS) {
				done(Unfinished(noVerdict(stderr, "The published plugin stays live.", context, gate.toolRoot, temporaryRoot)));
				return;
			}
			if (status != 0) {
				final transcript = StringTools.trim(stderr + "\n" + stdout);
				done(Failed(findingFailure(transcript, emission, context, gate.toolRoot, temporaryRoot)));
				return;
			}
			if (StringTools.trim(stderr).length != 0) {
				done(Failed(qualityFailure("the pinned PHP quality process wrote an unexpected error transcript", context, gate.toolRoot, temporaryRoot)));
				return;
			}
			try {
				done(Passed(passedResult(stdout, emission, gate)));
			} catch (failure:CliFailure) {
				done(Failed(failure));
			}
		};
		return run;
	}

	static function unfinished(message:String):CliFailure {
		return new CliFailure("WPHX3402", message, 0, "format-and-static-check", null, [
			"There is no verdict yet: wphx dev runs the gate again after the next build, and wphx build runs it and waits for it."
		]);
	}

	/** The gate ran past its time limit and was stopped: no verdict, which is not a finding about the PHP. */
	static function timedOut(timeoutSeconds:Int, outcome:Null<String>):CliFailure {
		final limit = Std.string(timeoutSeconds);
		final message = "the PHP quality gate did not finish within its time limit of " + limit + " s, so it was stopped; there is no verdict";
		final remedy = (outcome == null ? "" : outcome + " ")
			+ "A busy machine can make the gate slow: run the command again, or allow more time with "
			+ TIMEOUT_VARIABLE
			+ "=<seconds> (now "
			+ limit
			+ "; the default is "
			+ Std.string(DEFAULT_TIMEOUT_SECONDS)
			+ ").";
		return new CliFailure("WPHX3402", message, 6, "format-and-static-check", null, [remedy]);
	}

	/** A tool of the gate stopped before it judged the PHP, such as PHPStan at its memory limit; run.php says which and why. */
	static function noVerdict(transcript:String, outcome:Null<String>, context:ProjectContext, toolRoot:String, temporaryRoot:String):CliFailure {
		final message = ~/^WPHX3402 /.replace(redact(StringTools.trim(transcript), context, toolRoot, temporaryRoot), "");
		return new CliFailure("WPHX3402", message, 6, "format-and-static-check", null, [
			(outcome == null ? "" : outcome + " ") +
			"If a second run stops the same way, report this message and the number of PHP files in the generated plugin at https://github.com/fullofcaffeine/wordpresshx/issues."
		]);
	}

	/**
		The time limit of a gate run in seconds: WPHX_PHP_QUALITY_TIMEOUT when
		it is set (a whole number from 1 to 86400), otherwise the default.
	**/
	static function timeoutSeconds():Int {
		final value = NodeGlobals.process().env.get(TIMEOUT_VARIABLE);
		if (value == null || value.length == 0) {
			return DEFAULT_TIMEOUT_SECONDS;
		}
		final parsed = ~/^[1-9][0-9]{0,4}$/.match(value) ? Std.parseInt(value) : null;
		if (parsed == null || parsed > MAXIMUM_TIMEOUT_SECONDS) {
			final message = TIMEOUT_VARIABLE + " must be a whole number of seconds from 1 to " + Std.string(MAXIMUM_TIMEOUT_SECONDS) + ", but it is \""
				+ value + "\"";
			final remedy = "Set "
				+ TIMEOUT_VARIABLE
				+ " to the number of seconds the PHP quality gate may run, or unset it for the default of "
				+ Std.string(DEFAULT_TIMEOUT_SECONDS)
				+ " s.";
			throw new CliFailure("WPHX3403", message, 2, "format-and-static-check", null, [remedy]);
		}
		return parsed;
	}

	/**
		The arguments of run.php: the stage, the project's gate cache when
		`useCache` and it can be used, the custom capabilities that the
		plugin declares, which the coding standards then know in this run, and
		the staged copies of the `externPhp` files, whose functions and classes
		PHPStan then knows.
	**/
	static function runArguments(context:ProjectContext, emission:PluginEmission, gate:PluginPhpQualityGate, temporaryRoot:String, pluginRoot:String,
			useCache:Bool):Array<String> {
		final arguments = [Path.join(gate.toolRoot, "run.php"), pluginRoot];
		final cache = useCache ? cacheDirectory(context) : null;
		if (cache != null) {
			arguments.push("--cache=" + cache);
		}
		if (emission.customCapabilities.length > 0) {
			arguments.push("--custom-capabilities=" + emission.customCapabilities.join(","));
		}
		if (emission.externPhp.length > 0) {
			arguments.push("--extern-php=" + Path.join(temporaryRoot, EXTERN_DIRECTORY));
		}
		return arguments;
	}

	/**
		`<state root>/runtime/php-quality`, created when missing, or null when it
		cannot be used (then the gate runs without a cache, as `check` does).
		run.php keeps a copy of the staged plugin and PHPStan's temporary
		directory there, so PHPStan's parsed stubs and compiled configuration
		stay warm; it keeps no results. A lock in it lets one run use it at a
		time. Like the reuse record, it is trusted as the project's
		other files are, and the managed .gitignore keeps it out of Git.
	**/
	static function cacheDirectory(context:ProjectContext):Null<String> {
		final runtime = runtimeDirectory(context);
		if (runtime == null) {
			return null;
		}
		try {
			final cache = Path.join(runtime, CACHE_DIRECTORY);
			if (!Fs.existsSync(cache)) {
				Fs.mkdirSync(cache, 0x1c0);
			}
			final stats = Fs.lstatSync(cache);
			return stats.isSymbolicLink() || !stats.isDirectory() ? null : cache;
		} catch (_:Exception) {
			return null;
		} catch (_:Error) {
			return null;
		}
	}

	/** `<state root>/runtime`, created when missing, or null when it is not a real directory or cannot be created. */
	static function runtimeDirectory(context:ProjectContext):Null<String> {
		try {
			final runtime = Path.join(context.bootstrap.root, context.bootstrap.stateRoot, "runtime");
			if (!Fs.existsSync(runtime)) {
				Fs.mkdirSync(runtime, 0x1c0);
			}
			final stats = Fs.lstatSync(runtime);
			return stats.isSymbolicLink() || !stats.isDirectory() ? null : runtime;
		} catch (_:Exception) {
			return null;
		} catch (_:Error) {
			return null;
		}
	}

	/**
		The identity of the PHP that the gate reads: each staged file's path
		and SHA-256, and those of the `externPhp` files. So a function that
		goes from the other plugin's file is looked for again.
	**/
	public static function stageIdentity(emission:PluginEmission):String {
		final staged = [for (file in emission.files) if (file.lane.inQualityGate()) file];
		staged.sort((left, right) -> compareText(left.relativePath, right.relativePath));
		return OwnershipJson.digestValue(OwnershipJson.object([
			"externPhp" => OwnershipJson.array([
				for (file in emission.externPhp)
					OwnershipJson.object(["path" => file.path, "sha256" => file.sha256])
			]),
			"files" => OwnershipJson.array([
				for (file in staged)
					OwnershipJson.object(["path" => file.relativePath, "sha256" => file.sha256])
			])
		]));
	}

	static function prepareGate(context:ProjectContext, emission:PluginEmission):PluginPhpQualityGate {
		final policy = loadPolicy();
		final toolRoot = resolveToolRoot();
		verifyPolicy(toolRoot, policy);
		final policySha256 = policyDigest(policy);
		final composerLockSha256 = policyFile(policy, "composer.lock").sha256;
		return {
			toolRoot: toolRoot,
			policySha256: policySha256,
			composerLockSha256: composerLockSha256,
			key: reuseKey(toolRoot, emission, policySha256, composerLockSha256),
			timeoutSeconds: timeoutSeconds()
		};
	}

	static function reusedResult(context:ProjectContext, emission:PluginEmission, gate:PluginPhpQualityGate):Null<PluginPhpQualityResult> {
		final key = gate.key;
		if (key == null) {
			return null;
		}
		final stored = storedReceipt(context, key);
		if (stored == null) {
			return null;
		}
		try {
			return qualityResult(emission, decodeReceipt(stored, emission, gate.policySha256, gate.composerLockSha256), true, null);
		} catch (_:CliFailure) {
			// A stored receipt that contradicts this emission or policy is ignored; the gate runs.
			return null;
		}
	}

	static function passedResult(receiptSource:String, emission:PluginEmission, gate:PluginPhpQualityGate):PluginPhpQualityResult {
		final receipt = decodeReceipt(receiptSource, emission, gate.policySha256, gate.composerLockSha256);
		final key = gate.key;
		return qualityResult(emission, receipt, false, key == null ? null : reuseRecord(key, receiptSource));
	}

	/**
		Write the files that the gate checks below `temporaryRoot/plugin`, and
		the `externPhp` files, numbered, below `temporaryRoot/extern-php`;
		returns the first directory.
	**/
	static function stage(temporaryRoot:String, emission:PluginEmission):String {
		final pluginRoot = Path.join(temporaryRoot, "plugin");
		ensureDirectory(pluginRoot);
		for (file in emission.files) {
			// Block assets are official @wordpress/scripts output, not generated PHP source, and a
			// theme's hand-written template is the author's code (lint only, see `handWritten`).
			if (file.lane.inQualityGate()) {
				write(pluginRoot, file.relativePath, file.bytes);
			}
		}
		for (index in 0...emission.externPhp.length) {
			write(temporaryRoot, EXTERN_DIRECTORY + "/" + index + ".php", emission.externPhp[index].bytes);
		}
		return pluginRoot;
	}

	/**
		A theme's hand-written templates (`Templates.external`). The full gate
		does not check them: they are the author's PHP, not wphx's, and their
		output is not escaped by wphx. `validate`, which every theme build,
		check and `wphx dev` generation runs (`planForDevelopment` is a
		plugin's), runs `php -l` on them before a stored gate result is reused,
		so a syntax error never reaches WordPress.
	**/
	static function handWritten(emission:PluginEmission):Array<PluginEmittedFile> {
		return [for (file in emission.files) if (file.lane == ThemeExternal) file];
	}

	/** `php -l` for each `externPhp` file: PHPStan skips a file that does not parse without a word, and would then find no function in it. */
	static function lintExternPhp(context:ProjectContext, emission:PluginEmission, toolRoot:String):Void {
		if (emission.externPhp.length == 0) {
			return;
		}
		inPrivateDirectory(context, toolRoot, temporaryRoot -> {
			for (file in emission.externPhp) {
				final found = syntaxError(temporaryRoot, "extern.php", file.bytes, file.path, toolRoot);
				if (found != null) {
					throw new CliFailure("WPHX3400", "php -l found an error in " + file.path + ", which `externPhp` names: " + found, 6,
						"format-and-static-check", file.path, [
							"Fix the PHP of " + file.path + ", or name another file that declares the functions."
						]);
				}
			}
		});
	}

	/** `php -l` for each of `files`, written to a private directory first; the first syntax error fails with WPHX3400. */
	static function lint(context:ProjectContext, files:Array<PluginEmittedFile>, toolRoot:String):Void {
		if (files.length == 0) {
			return;
		}
		inPrivateDirectory(context, toolRoot, temporaryRoot -> {
			for (file in files) {
				final author = file.authorSource;
				final found = syntaxError(temporaryRoot, file.relativePath, file.bytes, author == null ? file.relativePath : author, toolRoot);
				if (found != null && author != null) {
					throw new CliFailure("WPHX3400",
						"php -l found an error in the hand-written template " + author + " (" + file.relativePath + "): " + found, 6,
						"format-and-static-check", author, ["Fix the PHP of " + author + ", then build again. Nothing was published."]);
				}
				if (found != null) {
					throw new CliFailure("WPHX3400", "php -l found an error in the generated " + file.relativePath + ": " + found, 6,
						"format-and-static-check", null, [
							"The generated PHP does not parse, which is a WordPressHx bug: report it with this message. Nothing was published; the last plugin stays live."
						]);
				}
			}
		});
	}

	/** What `php -l` says about `bytes`, written as `name` below `temporaryRoot`, with `shown` for its path; null when they parse. */
	static function syntaxError(temporaryRoot:String, name:String, bytes:Buffer, shown:String, toolRoot:String):Null<String> {
		write(temporaryRoot, name, bytes);
		final path = Path.join(temporaryRoot, name);
		final result:ChildProcessSpawnSyncResult = ChildProcess.spawnSync("php", ["-l", path], {
			cwd: toolRoot,
			encoding: "utf8",
			timeout: 30000,
			stdio: ["ignore", "pipe", "pipe"]
		});
		if (result.error != null) {
			// No exit status: `php` did not run at all, usually because it is not on PATH.
			throw new CliFailure("WPHX3400",
				"could not run `php -l` to check the generated PHP before publishing: `php` did not start (" + result.error.message + ")", 6,
				"format-and-static-check", null, [
					"Put PHP 8 on PATH as `php` (the PHP that also runs the PHP quality gate), then save again. Nothing was published; the last plugin stays live."
				]);
		}
		CompileInterrupted.check(result, "the PHP syntax check (php -l)", "format-and-static-check");
		if (result.status == 0) {
			return null;
		}
		// php.ini decides which of the two has the reason.
		final transcript = StringTools.trim(Std.string(result.stdout) + "\n" + Std.string(result.stderr));
		return StringTools.replace(StringTools.replace(StringTools.replace(transcript, path, shown), "\r", " "), "\n", " | ");
	}

	/** Run `work` with a new private directory, which is removed after it, whatever happens. */
	static function inPrivateDirectory(context:ProjectContext, toolRoot:String, work:String->Void):Void {
		final temporaryRoot = PrivateTemporaryDirectory.create(TEMPORARY_PREFIX);
		try {
			work(temporaryRoot);
			removeTemporary(temporaryRoot);
		} catch (failure:CliFailure) {
			removeTemporary(temporaryRoot);
			throw failure;
		} catch (failure:Exception) {
			removeTemporary(temporaryRoot);
			throw qualityFailure(failure.message, context, toolRoot, temporaryRoot);
		} catch (failure:Error) {
			removeTemporary(temporaryRoot);
			throw qualityFailure(failure.message, context, toolRoot, temporaryRoot);
		}
	}

	/**
		Store the passing result of a gate that ran, after its generation was
		published. A record that cannot be written costs the next build a full
		run, so a failure here never fails the build.
	**/
	public static function remember(context:ProjectContext, quality:PluginPhpQualityResult):Void {
		final record = quality.reuseRecord;
		if (record == null) {
			return;
		}
		final runtime = runtimeDirectory(context);
		if (runtime == null) {
			return;
		}
		var temporary:Null<String> = null;
		try {
			final target = Path.join(runtime, REUSE_FILE);
			final candidate = target + "." + Std.string(NodeGlobals.process().pid) + ".tmp";
			temporary = candidate;
			if (Fs.existsSync(candidate)) {
				Fs.unlinkSync(candidate);
			}
			Fs.writeFileSync(candidate, record, {flag: "wx", mode: 0x180});
			Fs.renameSync(candidate, target);
			temporary = null;
		} catch (_:Exception) {} catch (_:Error) {}
		if (temporary != null) {
			try {
				Fs.unlinkSync(temporary);
			} catch (_:Exception) {} catch (_:Error) {}
		}
	}

	static function qualityResult(emission:PluginEmission, receipt:PluginPhpQualityReceipt, reused:Bool, reuseRecord:Null<Buffer>):PluginPhpQualityResult {
		return new PluginPhpQualityResult(receipt.policyId, receipt.policySha256, receipt.composerLockSha256, receipt.wordpressStubsSha256,
			receipt.phpFileCount, receipt.publicPhpFileCount, receipt.privatePhpFileCount, receipt.classmapEntries, renderReport(emission, receipt), reused,
			reuseRecord);
	}

	/** Everything the gate's verdict depends on, or null when part of it cannot be read (the gate then runs and is not stored). */
	static function reuseKey(toolRoot:String, emission:PluginEmission, policySha256:String, composerLockSha256:String):Null<JsonValue> {
		try {
			// The same `php`, run from the same directory, as the gate below.
			final runtime = PhpRuntimeProbe.report(toolRoot);
			if (runtime == null) {
				return null;
			}
			return OwnershipJson.object([
				"composerLockSha256" => composerLockSha256,
				"customCapabilities" => emission.customCapabilities.join(","),
				"installedToolsSha256" => OwnershipJson.digest(Fs.readFileSync(Path.join(toolRoot, "vendor/composer/installed.json"))),
				"phpRuntimeSha256" => Content.digest(runtime),
				"policySha256" => policySha256,
				"stageSha256" => stageIdentity(emission),
				"wphxSha256" => wphxDigest()
			]);
		} catch (_:Exception) {
			return null;
		} catch (_:Error) {
			return null;
		}
	}

	static function reuseRecord(key:JsonValue, receipt:String):Buffer {
		return OwnershipJson.encodeDocument(OwnershipJson.object(["key" => key, "receipt" => receipt, "schema" => REUSE_SCHEMA]));
	}

	/** The stored passing receipt when the record's key equals `key`; null for anything else. */
	static function storedReceipt(context:ProjectContext, key:JsonValue):Null<String> {
		final runtime = Path.join(context.bootstrap.root, context.bootstrap.stateRoot, "runtime");
		final path = Path.join(runtime, REUSE_FILE);
		try {
			if (!Fs.existsSync(path)) {
				return null;
			}
			final directory = Fs.lstatSync(runtime);
			if (directory.isSymbolicLink() || !directory.isDirectory()) {
				return null;
			}
			final stats = Fs.lstatSync(path);
			if (!stats.isFile() || stats.size > REUSE_MAX_BYTES) {
				return null;
			}
			final label = "PHP quality reuse record";
			final record = OwnershipJson.parseCanonical(Fs.readFileSync(path), label);
			ProjectContract.exactFields(record, ["key", "receipt", "schema"], label);
			if (ProjectContract.string(record, "schema", label) != REUSE_SCHEMA
				|| OwnershipJson.encode(ProjectContract.field(record, "key", label)) != OwnershipJson.encode(key)) {
				return null;
			}
			return ProjectContract.string(record, "receipt", label);
		} catch (_:Exception) {
			return null;
		} catch (_:Error) {
			return null;
		}
	}

	/**
		SHA-256 of every JavaScript file of the running wphx (the directory of its
		entry file, without following the php-quality and browser-sdk links), so
		a rebuilt wphx never reuses a result stored by another build of it.
	**/
	static function wphxDigest():String {
		final known = runningWphxSha256;
		if (known != null) {
			return known;
		}
		final arguments = NodeGlobals.process().argv;
		if (arguments.length < 2) {
			throw missingToolBundle();
		}
		final root = Path.dirname(Fs.realpathSync(Path.resolve(arguments[1])));
		final hash = Crypto.createHash(SHA256);
		for (relative in runtimeScripts(root, "")) {
			final bytes = Fs.readFileSync(Path.join(root, relative));
			hash.update(relative + "\x00" + Std.string(bytes.length) + "\x00", "utf8");
			hash.update(bytes);
		}
		final digest = hash.digest("hex");
		runningWphxSha256 = digest;
		return digest;
	}

	static function runtimeScripts(root:String, relative:String):Array<String> {
		final names = Fs.readdirSync(relative.length == 0 ? root : Path.join(root, relative));
		names.sort(compareText);
		final result:Array<String> = [];
		for (name in names) {
			final child = relative.length == 0 ? name : relative + "/" + name;
			final stats = Fs.lstatSync(Path.join(root, child));
			if (stats.isDirectory()) {
				for (nested in runtimeScripts(root, child)) {
					result.push(nested);
				}
			} else if (stats.isFile() && StringTools.endsWith(name, ".js")) {
				result.push(child);
			}
		}
		return result;
	}

	static function loadPolicy():Array<PluginPhpQualityPolicyFile> {
		final declarations = [
			new PluginPhpQualityResource("composer.json", "wordpresshx-php-quality-composer-json"),
			new PluginPhpQualityResource("composer.lock", "wordpresshx-php-quality-composer-lock"),
			new PluginPhpQualityResource("phpcs-compat-private.xml", "wordpresshx-php-quality-phpcs-compat-private"),
			new PluginPhpQualityResource("phpcs-compat.xml", "wordpresshx-php-quality-phpcs-compat"),
			new PluginPhpQualityResource("phpcs-public.xml", "wordpresshx-php-quality-phpcs-public"),
			new PluginPhpQualityResource("phpstan-private.neon", "wordpresshx-php-quality-phpstan-private"),
			new PluginPhpQualityResource("phpstan-public.neon", "wordpresshx-php-quality-phpstan-public"),
			new PluginPhpQualityResource("run.php", "wordpresshx-php-quality-runner"),
			new PluginPhpQualityResource("toolchain.json", "wordpresshx-php-quality-toolchain")
		];
		final result:Array<PluginPhpQualityPolicyFile> = [];
		for (declaration in declarations) {
			final source = Resource.getString(declaration.resourceId);
			if (source == null || source.length == 0) {
				throw new CliFailure("WPHX3400", "the CLI is missing its embedded PHP quality policy", 70, "format-and-static-check");
			}
			final bytes = Buffer.from(source, "utf8");
			result.push(new PluginPhpQualityPolicyFile(declaration.relativePath, bytes, OwnershipJson.digest(bytes)));
		}
		return result;
	}

	static function resolveToolRoot():String {
		final arguments = NodeGlobals.process().argv;
		if (arguments.length < 2 || !Fs.existsSync(arguments[1])) {
			throw missingToolBundle();
		}
		final entry = Fs.realpathSync(Path.resolve(arguments[1]));
		final candidate = Path.join(Path.dirname(entry), TOOL_DIRECTORY);
		if (!Fs.existsSync(candidate)) {
			throw missingToolBundle();
		}
		final root = Fs.realpathSync(candidate);
		final stats = Fs.lstatSync(root);
		if (!stats.isDirectory() || stats.isSymbolicLink()) {
			throw missingToolBundle();
		}
		return root;
	}

	static function verifyPolicy(toolRoot:String, policy:Array<PluginPhpQualityPolicyFile>):Void {
		for (file in policy) {
			final absolute = Path.join(toolRoot, file.relativePath);
			if (!Fs.existsSync(absolute)) {
				throw policyMismatch(file.relativePath);
			}
			final stats = Fs.lstatSync(absolute);
			if (!stats.isFile() || stats.isSymbolicLink()) {
				throw policyMismatch(file.relativePath);
			}
			final bytes = Fs.readFileSync(absolute);
			if (bytes.length != file.bytes.length || OwnershipJson.digest(bytes) != file.sha256) {
				throw policyMismatch(file.relativePath);
			}
		}
		final vendorAutoload = Path.join(toolRoot, "vendor/autoload.php");
		if (!Fs.existsSync(vendorAutoload) || !Fs.lstatSync(vendorAutoload).isFile()) {
			throw missingToolBundle();
		}
	}

	static function decodeReceipt(source:String, emission:PluginEmission, expectedPolicySha256:String,
			expectedComposerLockSha256:String):PluginPhpQualityReceipt {
		if (!StringTools.endsWith(source, "\n")) {
			throw invalidReceipt("the PHP quality receipt is not newline terminated");
		}
		final fields = new Map<String, String>();
		final lines = source.substr(0, source.length - 1).split("\n");
		for (line in lines) {
			final separator = line.indexOf("=");
			if (separator <= 0 || separator == line.length - 1) {
				throw invalidReceipt("the PHP quality receipt contains a malformed field");
			}
			final name = line.substr(0, separator);
			if (fields.exists(name)) {
				throw invalidReceipt("the PHP quality receipt repeats field " + name);
			}
			fields.set(name, line.substr(separator + 1));
		}
		final expectedFields = [
			"autoloadMode",
			"classmapEntries",
			"composerLockSha256",
			"formatChangedFiles",
			"phpFileCount",
			"phpStanPrivateLevel",
			"phpStanPublicLevel",
			"policyId",
			"policySha256",
			"privatePhpFileCount",
			"publicPhpFileCount",
			"schema",
			"status",
			"wordpressStubsSha256"
		];
		if (fieldCount(fields) != expectedFields.length) {
			throw invalidReceipt("the PHP quality receipt has the wrong field count");
		}
		for (name in expectedFields) {
			if (!fields.exists(name)) {
				throw invalidReceipt("the PHP quality receipt omitted field " + name);
			}
		}
		final receipt = new PluginPhpQualityReceipt(requireField(fields, "autoloadMode"), parseInteger(fields, "classmapEntries"),
			requireSha256(fields, "composerLockSha256"), parseInteger(fields, "formatChangedFiles"), parseInteger(fields, "phpFileCount"),
			parseInteger(fields, "phpStanPrivateLevel"), parseInteger(fields, "phpStanPublicLevel"), requireField(fields, "policyId"),
			requireSha256(fields, "policySha256"), parseInteger(fields, "privatePhpFileCount"), parseInteger(fields, "publicPhpFileCount"),
			requireField(fields, "schema"), requireField(fields, "status"), requireSha256(fields, "wordpressStubsSha256"));
		validateReceipt(receipt, emission, expectedPolicySha256, expectedComposerLockSha256);
		return receipt;
	}

	static function validateReceipt(receipt:PluginPhpQualityReceipt, emission:PluginEmission, expectedPolicySha256:String,
			expectedComposerLockSha256:String):Void {
		var expectedPublic = 0;
		var expectedPrivate = 0;
		for (file in emission.files) {
			if (!file.lane.inQualityGate() || !StringTools.endsWith(file.relativePath, ".php")) {
				continue;
			}
			if (StringTools.startsWith(file.relativePath, "private/wordpresshx/")) {
				expectedPrivate++;
			} else {
				expectedPublic++;
			}
		}
		final hasPrivate = expectedPrivate > 0;
		final expectedAutoload = hasPrivate ? "authoritative-private-classmap" : "native-require-closure";
		if (receipt.schema != RECEIPT_SCHEMA
			|| receipt.status != "passed"
			|| receipt.policyId != POLICY_ID
			|| receipt.policySha256 != expectedPolicySha256
			|| receipt.composerLockSha256 != expectedComposerLockSha256
			|| receipt.wordpressStubsSha256 != WORDPRESS_STUBS_SHA256
			|| receipt.formatChangedFiles != 0
			|| receipt.phpStanPublicLevel != 6
			|| receipt.phpStanPrivateLevel != (hasPrivate ? 0 : -1)
			|| receipt.autoloadMode != expectedAutoload
			|| receipt.publicPhpFileCount != expectedPublic
			|| receipt.privatePhpFileCount != expectedPrivate
			|| receipt.phpFileCount != expectedPublic + expectedPrivate
			|| (hasPrivate ? receipt.classmapEntries <= 0 : receipt.classmapEntries != 0)) {
			throw invalidReceipt("the PHP quality receipt contradicts the exact emitted plugin or policy");
		}
	}

	static function renderReport(emission:PluginEmission, receipt:PluginPhpQualityReceipt):Buffer {
		final files:Array<JsonValue> = [
			for (file in emission.files)
				ScaffoldJson.object([
					ScaffoldJson.field("lane", ScaffoldJson.text(file.lane.label())),
					ScaffoldJson.field("path", ScaffoldJson.text(file.relativePath)),
					ScaffoldJson.field("role", ScaffoldJson.text(file.role)),
					ScaffoldJson.field("sha256", ScaffoldJson.text(file.sha256)),
					ScaffoldJson.field("sizeBytes", ScaffoldJson.number(file.bytes.length))
				])
		];
		final tools:Array<JsonValue> = [
			tool("composer", "2.10.2"),
			tool("php-stubs/wordpress-stubs", "7.0.0"),
			tool("phpcompatibility/phpcompatibility-wp", "2.1.8"),
			tool("phpstan/phpstan", "2.2.5"),
			tool("squizlabs/php_codesniffer", "3.13.6"),
			tool("wp-coding-standards/wpcs", "3.4.1")
		];
		return Buffer.from(ScaffoldJson.document(ScaffoldJson.object([
			ScaffoldJson.field("schema", ScaffoldJson.text(REPORT_SCHEMA)),
			ScaffoldJson.field("status", ScaffoldJson.text(receipt.status)),
			ScaffoldJson.field("policy", ScaffoldJson.object([
				ScaffoldJson.field("id", ScaffoldJson.text(receipt.policyId)),
				ScaffoldJson.field("sha256", ScaffoldJson.text(receipt.policySha256)),
				ScaffoldJson.field("composerLockSha256", ScaffoldJson.text(receipt.composerLockSha256)),
				ScaffoldJson.field("wordpressStubsSha256", ScaffoldJson.text(receipt.wordpressStubsSha256))
			])),
			ScaffoldJson.field("checks", ScaffoldJson.object([
				ScaffoldJson.field("autoload", ScaffoldJson.text(receipt.autoloadMode)),
				ScaffoldJson.field("classmapEntries", ScaffoldJson.number(receipt.classmapEntries)),
				ScaffoldJson.field("duplicateSymbols", ScaffoldJson.text("none")),
				ScaffoldJson.field("formatChangedFiles", ScaffoldJson.number(receipt.formatChangedFiles)),
				ScaffoldJson.field("phpFileCount", ScaffoldJson.number(receipt.phpFileCount)),
				ScaffoldJson.field("phpStanPrivateLevel", ScaffoldJson.number(receipt.phpStanPrivateLevel)),
				ScaffoldJson.field("phpStanPublicLevel", ScaffoldJson.number(receipt.phpStanPublicLevel)),
				ScaffoldJson.field("privatePhpFileCount", ScaffoldJson.number(receipt.privatePhpFileCount)),
				ScaffoldJson.field("publicPhpFileCount", ScaffoldJson.number(receipt.publicPhpFileCount)),
				ScaffoldJson.field("syntaxFloor", ScaffoldJson.text("7.4.33")),
				ScaffoldJson.field("wordpressCodingStandards", ScaffoldJson.text("passed"))
			])),
			ScaffoldJson.field("tools", ScaffoldJson.array(tools)),
			ScaffoldJson.field("files", ScaffoldJson.array(files))
		]), false), "utf8");
	}

	static function tool(id:String, version:String):JsonValue {
		return ScaffoldJson.object([
			ScaffoldJson.field("id", ScaffoldJson.text(id)),
			ScaffoldJson.field("version", ScaffoldJson.text(version))
		]);
	}

	static function policyDigest(policy:Array<PluginPhpQualityPolicyFile>):String {
		var source = "";
		for (file in policy) {
			source += file.relativePath + "\x00" + file.sha256 + "\x00";
		}
		return OwnershipJson.digest(Buffer.from(source, "utf8"));
	}

	static function policyFile(policy:Array<PluginPhpQualityPolicyFile>, relativePath:String):PluginPhpQualityPolicyFile {
		for (file in policy) {
			if (file.relativePath == relativePath) {
				return file;
			}
		}
		throw policyMismatch(relativePath);
	}

	static function requireField(fields:Map<String, String>, name:String):String {
		final value = fields.get(name);
		if (value == null) {
			throw invalidReceipt("the PHP quality receipt omitted field " + name);
		}
		return value;
	}

	static function fieldCount(fields:Map<String, String>):Int {
		var count = 0;
		for (_name in fields.keys()) {
			count++;
		}
		return count;
	}

	static function requireSha256(fields:Map<String, String>, name:String):String {
		final value = requireField(fields, name);
		if (!~/^[0-9a-f]{64}$/.match(value)) {
			throw invalidReceipt("the PHP quality receipt field " + name + " is not a lowercase SHA-256");
		}
		return value;
	}

	static function parseInteger(fields:Map<String, String>, name:String):Int {
		final source = requireField(fields, name);
		if (!~/^(?:0|-?[1-9][0-9]*)$/.match(source)) {
			throw invalidReceipt("the PHP quality receipt field " + name + " is not an integer");
		}
		final value = Std.parseInt(source);
		if (value == null || Std.string(value) != source) {
			throw invalidReceipt("the PHP quality receipt field " + name + " is outside the supported integer range");
		}
		return value;
	}

	static function write(root:String, relativePath:String, bytes:Buffer):Void {
		Content.safeRelativePath(relativePath, "emitted plugin path");
		final absolute = Path.resolve(root, relativePath);
		ensureDirectory(Path.dirname(absolute));
		Fs.writeFileSync(absolute, bytes, {flag: "wx", mode: 0x180});
	}

	static function ensureDirectory(path:String):Void {
		if (Fs.existsSync(path)) {
			return;
		}
		final parent = Path.dirname(path);
		if (parent != path) {
			ensureDirectory(parent);
		}
		Fs.mkdirSync(path, 0x1c0);
	}

	static function removeTemporary(root:String):Void {
		final prefix = Path.join(Os.tmpdir(), TEMPORARY_PREFIX);
		if (!StringTools.startsWith(root, prefix) || !Fs.existsSync(root)) {
			return;
		}
		removeTree(root);
	}

	static function removeTree(path:String):Void {
		final stats = Fs.lstatSync(path);
		if (stats.isSymbolicLink() || stats.isFile()) {
			Fs.unlinkSync(path);
			return;
		}
		if (!stats.isDirectory()) {
			throw new CliFailure("WPHX3400", "the private PHP quality stage changed to a special file", 70, "format-and-static-check");
		}
		final names = Fs.readdirSync(path);
		names.sort(compareText);
		for (name in names) {
			removeTree(Path.join(path, name));
		}
		Fs.rmdirSync(path);
	}

	static function missingToolBundle():CliFailure {
		return new CliFailure("WPHX3400", "the exact PHP quality bundle is absent beside the wphx executable", 6, "format-and-static-check", null,
			["Restore the complete @wordpress-hx/cli installation and rerun the command."]);
	}

	static function policyMismatch(relativePath:String):CliFailure {
		return new CliFailure("WPHX3400", "the installed PHP quality policy differs from the policy embedded in the CLI", 6, "format-and-static-check",
			TOOL_DIRECTORY + "/" + relativePath, ["Restore the complete @wordpress-hx/cli installation and rerun the command."]);
	}

	static function invalidReceipt(message:String):CliFailure {
		return new CliFailure("WPHX3400", message, 70, "format-and-static-check", null,
			["Restore the exact PHP quality bundle; publication was not attempted."]);
	}

	/** One line of a tool's transcript, without the paths of this machine. */
	static function redact(message:String, context:ProjectContext, toolRoot:String, temporaryRoot:String):String {
		var redacted = StringTools.replace(message, context.bootstrap.root, "<project-root>");
		redacted = StringTools.replace(redacted, toolRoot, "<php-quality-root>");
		redacted = StringTools.replace(redacted, temporaryRoot, "<private-stage>");
		redacted = StringTools.replace(redacted, "\r", " ");
		return StringTools.trim(StringTools.replace(redacted, "\n", " | "));
	}

	/**
		The failure of a gate that found something. When all of it is PHP names
		that PHPStan does not know, the author's externs name them: wphx's own
		PHP uses only WordPress. The error then says that, and what to do.
	**/
	static function findingFailure(transcript:String, emission:PluginEmission, context:ProjectContext, toolRoot:String, temporaryRoot:String):CliFailure {
		if (transcript.length == 0) {
			return qualityFailure("the pinned PHP quality process failed", context, toolRoot, temporaryRoot);
		}
		final start = transcript.indexOf(PRIVATE_FINDINGS);
		final findings = start < 0 ? [] : redact(transcript.substr(start + PRIVATE_FINDINGS.length), context, toolRoot, temporaryRoot).split(" | ");
		final unknown = ~/^.*[\/\\]wphx_internal[\/\\][a-z0-9]+[\/\\](.+\.php):[0-9]+:(.+)\. \[identifier=(?:function|class|staticMethod)\.notFound\]$/;
		final names:Array<String> = [];
		for (finding in findings) {
			// A name in wphx's own namespace is a class that wphx did not generate: its fault, not the author's.
			if (!unknown.match(finding) || unknown.matched(2).indexOf("wphx_internal") >= 0) {
				return qualityFailure(transcript, context, toolRoot, temporaryRoot);
			}
			final name = StringTools.replace(unknown.matched(1), "\\", "/") + ": " + unknown.matched(2);
			// One class may use the name on several lines, which are lines of the generated PHP.
			if (names.indexOf(name) < 0) {
				names.push(name);
			}
		}
		if (names.length == 0) {
			return qualityFailure(transcript, context, toolRoot, temporaryRoot);
		}
		final named = [for (file in emission.externPhp) file.path].join(", ");
		return new CliFailure("WPHX3404",
			"your Haxe code uses PHP that is not in WordPress 7.0"
			+ (named == "" ? "" : ", nor in the files of `externPhp` (" + named + ")")
			+ ": "
			+ names.join(" | "),
			6, "format-and-static-check", null, [
				"If a name is misspelt, correct it in your extern. If another plugin declares it, name a PHP file of that plugin in `WordPress.plugin`, such as `externPhp: [\"../old-shop/old-shop.php\"]`: wphx reads the file to find its functions and classes, and does not run it or put it in the ZIP."
			]);
	}

	static function qualityFailure(message:String, context:ProjectContext, toolRoot:String, temporaryRoot:String):CliFailure {
		return new CliFailure("WPHX3400", redact(message, context, toolRoot, temporaryRoot), 6, "format-and-static-check", null, [
			"Fix the reported generated-PHP violation and rerun; no failing generation was published."
		]);
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : left > right ? 1 : 0;
	}
}

/** What the PHP quality step of a build decided (see `PluginPhpQuality.planForDevelopment`). */
enum PluginPhpQualityPlan {
	/** The gate passed: it ran, or a stored passing result for the same PHP was reused. */
	Checked(result:PluginPhpQualityResult);

	/** `wphx dev`: the changed PHP files passed `php -l`; the full gate runs after publication. */
	Deferred(gate:DeferredPhpQuality);
}

/**
	The verified policy and tools of one gate run, the reuse key of its
	emission (null when part of it cannot be read), and how long the run may take.
**/
typedef PluginPhpQualityGate = {
	final toolRoot:String;
	final policySha256:String;
	final composerLockSha256:String;
	final key:Null<JsonValue>;
	final timeoutSeconds:Int;
}

/** Node's `child_process.spawnSync`, typed for the result fields that the gate reads. */
@:jsRequire("child_process")
private extern class GateProcess {
	static function spawnSync(command:String, arguments:Array<String>, options:ChildProcessSpawnSyncOptions):GateProcessResult;
}

private typedef GateProcessResult = {
	final status:Null<Int>;
	final stdout:Null<String>;
	final stderr:Null<String>;
	final error:Null<GateProcessError>;
}

/** The error spawnSync reports: `ETIMEDOUT` when the time limit stopped the process, otherwise why it did not run. */
@:native("Error")
private extern class GateProcessError extends js.lib.Error {
	/** Undefined for an error that is not a system error. */
	final code:Null<String>;
}

private class PluginPhpQualityResource {
	public final relativePath:String;
	public final resourceId:String;

	public function new(relativePath:String, resourceId:String) {
		this.relativePath = relativePath;
		this.resourceId = resourceId;
	}
}

private class PluginPhpQualityPolicyFile {
	public final relativePath:String;
	public final bytes:Buffer;
	public final sha256:String;

	public function new(relativePath:String, bytes:Buffer, sha256:String) {
		this.relativePath = relativePath;
		this.bytes = bytes;
		this.sha256 = sha256;
	}
}

private class PluginPhpQualityReceipt {
	public final autoloadMode:String;
	public final classmapEntries:Int;
	public final composerLockSha256:String;
	public final formatChangedFiles:Int;
	public final phpFileCount:Int;
	public final phpStanPrivateLevel:Int;
	public final phpStanPublicLevel:Int;
	public final policyId:String;
	public final policySha256:String;
	public final privatePhpFileCount:Int;
	public final publicPhpFileCount:Int;
	public final schema:String;
	public final status:String;
	public final wordpressStubsSha256:String;

	public function new(autoloadMode:String, classmapEntries:Int, composerLockSha256:String, formatChangedFiles:Int, phpFileCount:Int,
			phpStanPrivateLevel:Int, phpStanPublicLevel:Int, policyId:String, policySha256:String, privatePhpFileCount:Int, publicPhpFileCount:Int,
			schema:String, status:String, wordpressStubsSha256:String) {
		this.autoloadMode = autoloadMode;
		this.classmapEntries = classmapEntries;
		this.composerLockSha256 = composerLockSha256;
		this.formatChangedFiles = formatChangedFiles;
		this.phpFileCount = phpFileCount;
		this.phpStanPrivateLevel = phpStanPrivateLevel;
		this.phpStanPublicLevel = phpStanPublicLevel;
		this.policyId = policyId;
		this.policySha256 = policySha256;
		this.privatePhpFileCount = privatePhpFileCount;
		this.publicPhpFileCount = publicPhpFileCount;
		this.schema = schema;
		this.status = status;
		this.wordpressStubsSha256 = wordpressStubsSha256;
	}
}
