package wordpresshx.cli.project;

import haxe.Exception;
import haxe.Timer;
import js.Node;
import js.node.events.EventEmitter.Event;
import wordpresshx.cli.CliEventStream;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.CliInvocation;
import wordpresshx.cli.CliJson;
import wordpresshx.cli.NodeGlobals;
import wordpresshx.cli.project.development.CommentBlindInputs;
import wordpresshx.cli.project.development.DevelopmentPlanReader;
import wordpresshx.cli.project.development.DevelopmentProject;
import wordpresshx.cli.project.development.EffectiveInputSnapshot;
import wordpresshx.cli.project.development.ServiceSupervisor;
import wordpresshx.cli.project.DeferredPhpQuality.DeferredPhpQualityOutcome;
import wordpresshx.cli.project.DeferredPhpQuality.DeferredPhpQualityRun;

/** Serialized development orchestrator: build, watch, retain, and cleanly stop. **/
class DevEngine {
	static inline final DEBOUNCE_MS = 100;
	static inline final UNCHANGED_NO_RELOAD = "nothing was published: the generation equals the live one; no reload";
	static inline final RECORDS_NO_RELOAD = "the plugin files did not change, only the build records; no reload";
	static inline final QUALITY_LIVE = "The dev site runs this PHP, but wphx build and wphx check refuse it until the gate passes.";
	static inline final QUALITY_REMEDIATION = '$QUALITY_LIVE Generated PHP that fails the gate is a WordPressHx bug: report it with this message. The warning repeats after each build until a later save passes the gate.';
	static var active:Null<DevEngine>;

	final invocation:CliInvocation;
	final events:CliEventStream;
	final compiler:ManagedCompiler;
	final watcher:WatchGraph;
	final services:ServiceSupervisor;
	final pending:Map<String, Bool> = [];
	final sigintEvent:Event<Void->Void> = "SIGINT";
	final sigtermEvent:Event<Void->Void> = "SIGTERM";
	final sigbreakEvent:Event<Void->Void> = "SIGBREAK";
	final sighupEvent:Event<Void->Void> = "SIGHUP";
	final beforeExitEvent:Event<Int->Void> = "beforeExit";
	final outputErrorEvent:Event<js.lib.Error->Void> = "error";
	var context:ProjectContext;
	var debounce:Null<Timer>;
	var building = false;
	var shuttingDown = false;

	/** Reports a build that waits to publish (`beforePublication`) as stopped by a signal; null at any other time. */
	var stopBuild:Null<String->Void> = null;

	/** Whether a Ctrl-C (or SIGTERM) during the shutdown ended it without waiting (`forceExit`). */
	var forced = false;

	/** The background PHP quality gate and typing check that the shutdown cancelled; `forceExit` kills them. */
	var stoppingQuality:Null<DeferredPhpQualityRun> = null;

	var stoppingTypingCheck:Null<DirectTypingCheck> = null;

	/** The message of the last read of the inputs, when it failed; null after a read that succeeded. */
	var readFailure:Null<String> = null;

	var generation = 0;
	var buildSequence = 0;
	var lastManifestDigest:Null<String>;

	/** The running background PHP quality gate, if any; it checks the PHP of `qualityRun.stage`. */
	var qualityRun:Null<DeferredPhpQualityRun> = null;

	/** The running direct check of a typing error that the compile server reported, if any (DirectTypingCheck). */
	var typingCheck:Null<DirectTypingCheck> = null;

	/** `PluginPhpQuality.stageIdentity` of the live plugin's PHP, or null before the first plugin publish. */
	var livePhpStage:Null<String> = null;

	/** The failing verdict of the background gate about the live PHP, repeated after each build until it is replaced or a later gate passes. */
	var qualityFailure:Null<{
		stage:String,
		code:String,
		findings:String,
		remediations:Array<String>,
		buildId:String
	}> = null;

	/**
		The background PHP quality gate of the live PHP that has no verdict
		yet (the last build left it to run, and it has not passed or failed),
		or null. A save that changed only line comments runs it again, as any
		other build would.
	**/
	var pendingQuality:Null<DeferredPhpQuality> = null;

	/**
		`CommentBlindInputs.identity` of the inputs of the live generation,
		or null: before the first successful build, after a failed one, or
		when the last build published a project without a plugin. A save whose
		inputs have the same identity changed only line comments, and its
		build stands on the live generation (ProjectBuild.commentsOnly).
	**/
	var liveBlind:Null<String> = null;

	/**
		The `externPhp` files with their SHA-256, as the last build read them.
		They are no effective inputs, so the fingerprint does not show that one
		of them changed (`changedExternPhp`).
	**/
	var externPhp:Map<String, String> = [];

	/** `ProjectPackages.installed` when the last build began. */
	var builtInstall:Null<String> = null;

	public static function start(context:ProjectContext, invocation:CliInvocation, events:CliEventStream):Void {
		if (active != null) {
			throw new CliFailure("WPHX2101", "a development engine is already active in this process", 7, "watching");
		}
		final engine = new DevEngine(context, invocation, events);
		active = engine;
		engine.begin();
	}

	function new(context:ProjectContext, invocation:CliInvocation, events:CliEventStream) {
		this.context = context;
		this.invocation = invocation;
		this.events = events;
		this.compiler = new ManagedCompiler(message -> warning(message), message -> note(message), message -> serverWrong(message));
		this.watcher = new WatchGraph(context.bootstrap.root, changed, watcherProblem, checkInputs, warning);
		this.services = new ServiceSupervisor(events, failure -> serviceFatal(failure), invocation.fresh);
	}

	function begin():Void {
		// What an earlier wphx left in the temporary directory when it ended without its cleanup (SIGKILL, a crash).
		PrivateTemporaryDirectory.removeStale([
			CompileServerSession.TEMPORARY_PREFIX,
			WatchGraph.PROBE_PREFIX,
			BuildPublisher.TEMPORARY_PREFIX,
			PluginBuildPublisher.TEMPORARY_PREFIX,
			PluginEditorBuild.TEMPORARY_PREFIX,
			PluginMacroRuntime.TEMPORARY_PREFIX,
			PluginMarkupCompiler.TEMPORARY_PREFIX,
			PluginPhpQuality.TEMPORARY_PREFIX,
			PluginPrivateRuntimeCompiler.TEMPORARY_PREFIX
		]);
		final nodeProcess = NodeGlobals.process();
		nodeProcess.on(sigintEvent, onSigint);
		nodeProcess.on(sigtermEvent, onSigterm);
		// A closed terminal: the shell sends SIGHUP to its jobs (Windows: the console window was closed).
		nodeProcess.on(sighupEvent, onSighup);
		// Once its terminal has closed, each write fails (EIO), and a failed write that no listener takes ends Node
		// before the shutdown; a pipe whose reader ended fails the same way (EPIPE).
		nodeProcess.stdout.on(outputErrorEvent, outputClosed);
		nodeProcess.stderr.on(outputErrorEvent, outputClosed);
		if (nodeProcess.platform == "win32") {
			nodeProcess.on(sigbreakEvent, onSigbreak);
		}
		compiler.ensure(context, (available, started) -> {
			if (shuttingDown) {
				return;
			}
			if (available && started) {
				emitCompilerReady(context);
			}
			initialBuild();
		});
	}

	function initialBuild():Void {
		building = true;
		final attempt = context;
		// A save found by the read just after watch-ready can be the first of a burst,
		// even if the platform has yet to report a single file event.
		final finish = () -> finishAttempt(attempt, DEBOUNCE_MS);
		final buildId = nextBuildId();
		final failed = (failure:CliFailure) -> {
			retain(attempt, buildId, "initial", failure);
			activateWatcher(attempt, () -> {
				finish();
				if (Std.isOfType(failure, ServerTypingFailure)) {
					checkTyping(attempt);
				}
			});
		};
		guarded(failed, () -> {
			prepareServicePlan(attempt);
			builtInstall = ProjectPackages.installed(attempt);
			final blind = CommentBlindInputs.identity(attempt, PluginEditorBuild.exposedSdk());
			final publish = ProjectBuild.prepare(attempt, events, "initial", buildId, compiler.typeProject, true, false, generation + 1, true);
			beforePublication(attempt, buildId, "initial", () -> guarded(failed, () -> {
				final result = publish == null ? null : publish();
				if (result == null) {
					activateWatcher(attempt, finish);
					return;
				}
				generation++;
				lastManifestDigest = result.manifestDigest;
				liveBlind = result.commentBlind ? blind : null;
				settleQuality(result);
				reconcileServices(attempt, buildId, false, () -> {
					activateWatcher(attempt, () -> {
						finish();
						// After the watcher is live: the gate's processes compete with the first file events of a session.
						startQuality(attempt, buildId, result.deferredQuality);
					});
				});
			}));
		});
	}

	/** Run a part of a build. `failed` gets its failure, or an internal one for an exception that is no `CliFailure`. */
	static function guarded(failed:CliFailure->Void, part:Void->Void):Void {
		try {
			part();
		} catch (failure:CliFailure) {
			failed(failure);
		} catch (_:Exception) {
			failed(internalFailure());
		}
	}

	/**
		Publish a build (`next`) after Node has run the handler of a Ctrl-C
		that waits. The build blocks Node, so a signal that ended none of its
		steps, because it came between two of them, is seen only now; then the
		build is stopped (`shutdown`) and does not publish. Node reads signals
		between two turns of its event loop, and the first of the two callbacks
		may still run in the turn of the build.
	**/
	function beforePublication(attempt:ProjectContext, buildId:String, mode:String, next:Void->Void):Void {
		stopBuild = signal -> retain(attempt, buildId, mode, new CompileInterrupted("the build", signal, "ownership-publish"));
		Node.setImmediate(() -> Node.setImmediate(() -> {
			if (!shuttingDown) {
				stopBuild = null;
				next();
			}
		}));
	}

	/**
		Subscribe to the effective inputs, and say `watch-ready` once the
		subscriptions report events (WatchGraph.whenLive), then run `next`,
		which reads the inputs again: a save made before then is found by that
		read, and a save made after `watch-ready` raises an event.
	**/
	function activateWatcher(attempt:ProjectContext, next:Void->Void):Void {
		var subscribed = false;
		try {
			// `attempt` was read before the build, not just now: no digests, so no event counts as old news until the next read.
			subscribed = watcher.refresh(attempt, false);
		} catch (_:Exception) {
			watcherProblem("could not subscribe to the complete effective-input graph");
		}
		final ready = () -> {
			if (shuttingDown) {
				return;
			}
			if (invocation.services == "none") {
				events.stageSkipped("service-start", "development services disabled by --services=none", "initial");
			} else if (services.serviceCount() == 0) {
				events.stageSkipped("service-start", "current compiler generation contains no admitted development services", "initial");
			}
			events.emit("watch-ready", "watching", "ready", CliJson.object([
				"reason" =>
				CliJson.text(invocation.services == "none" ? "effective input graph subscribed after the initial transaction; compile/watch-only mode" : services.serviceCount() == 0 ? "effective input graph subscribed after the initial transaction; no typed services were declared" : "effective input graph subscribed after the initial transaction; typed services are ready")
			]));
			next();
		};
		if (subscribed) {
			watcher.whenLive(ready);
		} else {
			ready();
		}
	}

	function changed(path:String):Void {
		if (shuttingDown) {
			return;
		}
		pending.set(path, true);
		schedulePending(DEBOUNCE_MS);
	}

	function flush():Void {
		debounce = null;
		if (shuttingDown || pending.keys().hasNext() == false) {
			return;
		}
		if (building) {
			return;
		}
		final observedPaths = drainPending();
		building = true;
		var attempt:ProjectContext;
		final buildId = nextBuildId();
		try {
			watcher.inputsRead();
			attempt = ProjectLoader.resolve(ProjectLoader.discover(context.bootstrap.root), invocation.profile);
			readFailure = null;
			if (watcher.refresh(attempt, true)) {
				// A save made from the read above until the changed subscriptions report events may have raised no event.
				watcher.whenLive(checkInputs);
			}
		} catch (failure:CliFailure) {
			readFailure = failure.message;
			emitChanges(observedPaths);
			events.diagnostic(failure, context.profileId(), buildId);
			emitRetained(context, buildId, "rebuild", context.fingerprint(), "effective input graph resolution failed; last-good generation remains live");
			building = false;
			schedulePending();
			return;
		} catch (_:Exception) {
			final failure = internalFailure();
			readFailure = failure.message;
			emitChanges(observedPaths);
			events.diagnostic(failure, context.profileId(), buildId);
			emitRetained(context, buildId, "rebuild", context.fingerprint(), "unexpected graph resolution failure; last-good generation remains live");
			building = false;
			schedulePending();
			return;
		}
		final effectivePaths = changedPaths(context, attempt, false);
		final changedExtern = changedExternPhp();
		final paths = effectivePaths.length == 0 ? observedPaths : effectivePaths.concat(changedExtern.filter(path -> effectivePaths.indexOf(path) < 0));
		emitChanges(paths);
		if (changedExtern.length == 0 && attempt.fingerprint() == context.fingerprint() && !reinstalled(attempt)) {
			context = attempt;
			events.stageSkipped("watching", "filesystem event did not change the authenticated effective-input fingerprint", "rebuild");
			building = false;
			schedulePending();
			return;
		}
		events.emit("rebuild-scheduled", "watching", "running", CliJson.object([
			"mode" => CliJson.text("rebuild"),
			"buildId" => CliJson.text(buildId),
			"fingerprint" => CliJson.text(attempt.fingerprint()),
			"changedPaths" => CliJson.texts(paths),
			"coalescedChanges" => CliJson.number(paths.length)
		]));
		// A save that changes the source supersedes a direct check of the previous build's typing error; a save that
		// leaves the inputs as they were (returned above) lets the check finish.
		cancelTypingCheck();
		context = attempt;
		for (path in changedExtern) {
			// The live generation's verdict was about the old file, so no build may stand on it.
			liveBlind = null;
			// A build that fails before it reads the files has them behind it too: only a later change builds again.
			externPhp.set(path, ExternPhpFile.digest(attempt.bootstrap.root, path));
		}
		compiler.ensure(attempt, (available, started) -> {
			if (shuttingDown) {
				return;
			}
			if (available && started) {
				emitCompilerReady(attempt);
			}
			rebuild(attempt, buildId, compiler.typeProject);
		});
	}

	function rebuild(attempt:ProjectContext, buildId:String, compile:ProjectContext->Array<CliFailure>):Void {
		final blindLive = reinstalled(attempt) ? null : liveBlind;
		builtInstall = ProjectPackages.installed(attempt);
		// Until this build succeeds, the live generation stands for no inputs a later save could match.
		liveBlind = null;
		final failed = (failure:CliFailure) -> {
			retain(attempt, buildId, "rebuild", failure);
			repeatQualityFailure(attempt, buildId);
			finishAttempt(attempt);
			if (Std.isOfType(failure, ServerTypingFailure)) {
				checkTyping(attempt);
			}
		};
		guarded(failed, () -> {
			prepareServicePlan(attempt);
			final blind = CommentBlindInputs.identity(attempt, PluginEditorBuild.exposedSdk());
			final live = lastManifestDigest;
			final published = (result:Null<ProjectBuildResult>) -> {
				if (result == null) {
					repeatQualityFailure(attempt, buildId);
					finishAttempt(attempt);
					return;
				}
				generation++;
				lastManifestDigest = result.manifestDigest;
				liveBlind = result.commentBlind ? blind : null;
				settleQuality(result);
				if (!result.reload && !services.pluginBehind()) {
					// WordPress would load the same plugin files: a reload would only cost the developer the page's state.
					events.stageSkipped("watching", result.outcome == "unchanged" ? UNCHANGED_NO_RELOAD : RECORDS_NO_RELOAD, "rebuild");
				}
				reconcileServices(attempt, buildId, result.reload, () -> {
					repeatQualityFailure(attempt, buildId);
					finishAttempt(attempt);
					startQuality(attempt, buildId, result.deferredQuality);
				});
			};
			// Only the text of line comments changed since the live generation was built, unless that generation was replaced.
			final skipped = blind != null
				&& blind == blindLive
				&& live != null ? ProjectBuild.commentsOnly(attempt, events, buildId, generation + 1, live, livePhpStage, pendingQuality) : null;
			if (skipped != null) {
				published(skipped);
				return;
			}
			final publish = ProjectBuild.prepare(attempt, events, "rebuild", buildId, compile, true, false, generation + 1, true);
			beforePublication(attempt, buildId, "rebuild", () -> guarded(failed, () -> published(publish == null ? null : publish())));
		});
	}

	/**
		After the compile server reported a typing error, which the developer
		has already seen, check it with a direct compile in the background.
		A pass can come from a repair already undone when the child exits.
		It warrants a direct build, which must itself pass typing before
		we warn and drop the server. A newer build cancels the check.
	**/
	function checkTyping(attempt:ProjectContext):Void {
		if (shuttingDown || building || typingCheck != null) {
			return;
		}
		final install = builtInstall;
		try {
			typingCheck = DirectTypingCheck.start(attempt, passed -> {
				typingCheck = null;
				if (!passed || shuttingDown || !typingInputsCurrent(attempt, install)) {
					return;
				}
				rebuildDirectly(attempt, install);
			});
		} catch (_:Exception) {
			// Without a check, the reported error stands, as before.
			typingCheck = null;
		}
	}

	/**
		The direct child reads the live project. It can see a repair and exit
		before the watcher delivers the save or flush cancels the check. Compare
		the inputs again, since a save of identical bytes still allows a verdict.
	**/
	function typingInputsCurrent(attempt:ProjectContext, install:Null<String>):Bool {
		try {
			final latest = ProjectLoader.resolve(ProjectLoader.discover(attempt.bootstrap.root), invocation.profile);
			return latest.fingerprint() == attempt.fingerprint()
				&& ProjectPackages.installed(latest) == install
				&& changedExternPhp().length == 0;
		} catch (_:Exception) {
			// An unreadable project proves nothing about the server. The normal rebuild reports the problem.
			return false;
		}
	}

	function cancelTypingCheck():Void {
		final running = typingCheck;
		if (running != null) {
			running.cancel();
			typingCheck = null;
		}
	}

	/** Bypass the server for this build. Keep it if the direct build also rejects the source. */
	function rebuildDirectly(attempt:ProjectContext, install:Null<String>):Void {
		if (shuttingDown || building) {
			return;
		}
		building = true;
		final buildId = nextBuildId();
		events.emit("rebuild-scheduled", "watching", "running", CliJson.object([
			"mode" => CliJson.text("rebuild"),
			"buildId" => CliJson.text(buildId),
			"fingerprint" => CliJson.text(attempt.fingerprint()),
			"reason" => CliJson.text("the background typing check passed, so the build will check the project directly")
		]));
		rebuild(attempt, buildId, project -> compiler.typeDirectly(project, () -> {
			if (typingInputsCurrent(attempt, install)) {
				compiler.serverWrong("the compile server reported a typing error but both direct typing checks passed with no observed input change. The next build starts a new compile server");
			}
		}));
	}

	/**
		Record which PHP is live after a published (or unchanged) build. A
		background gate or a failing verdict about PHP that is no longer live is
		dropped: a cancelled run stores no receipt and reports nothing.
	**/
	function settleQuality(result:ProjectBuildResult):Void {
		livePhpStage = result.phpStage;
		pendingQuality = result.deferredQuality;
		final running = qualityRun;
		if (running != null && running.stage != livePhpStage) {
			running.cancel();
			qualityRun = null;
		}
		final failing = qualityFailure;
		if (failing != null && failing.stage != livePhpStage) {
			qualityFailure = null;
		}
	}

	/** Start the full PHP quality gate that a build left to run after publication, unless the live PHP already has a run or a verdict. */
	function startQuality(attempt:ProjectContext, buildId:String, deferred:Null<DeferredPhpQuality>):Void {
		if (deferred == null || shuttingDown || deferred.stage != livePhpStage || qualityRun != null || qualityFailure != null) {
			return;
		}
		final stage = deferred.stage;
		try {
			qualityRun = PluginPhpQuality.startDeferred(attempt, deferred, outcome -> qualityFinished(attempt, buildId, stage, outcome));
		} catch (failure:CliFailure) {
			qualityFinished(attempt, buildId, stage, Failed(failure));
		} catch (_:Exception) {
			qualityFinished(attempt, buildId, stage, Failed(internalFailure()));
		}
	}

	function qualityFinished(attempt:ProjectContext, buildId:String, stage:String, outcome:DeferredPhpQualityOutcome):Void {
		qualityRun = null;
		if (shuttingDown || stage != livePhpStage) {
			// The verdict is about PHP that is no longer live: no receipt, no warning.
			return;
		}
		switch outcome {
			case Passed(result):
				PluginPhpQuality.remember(attempt, result);
				qualityFailure = null;
				pendingQuality = null;
				events.diagnostic(new CliFailure("WPHX3401",
					"the PHP quality gate passed for the plugin that " + buildId + " published; wphx build and wphx check reuse this result", 0,
					"format-and-static-check", null, ["No action required."]),
					attempt.profileId(), buildId, "info");
			case Unfinished(failure):
				// No verdict: not a finding, and the next build runs the gate again.
				events.diagnostic(new CliFailure(failure.code,
					"no PHP quality verdict yet for the plugin that "
					+ buildId
					+ " published: "
					+ failure.message
					+ "; wphx dev runs the gate again after the next build",
					0, failure.stage, null, failure.remediations),
					attempt.profileId(), buildId, "warning");
			case Failed(failure):
				// PHP that the author's externs name (WPHX3404) is the author's to correct, and the failure says how.
				final remediations = failure.code == "WPHX3400" ? [QUALITY_REMEDIATION] : failure.remediations.concat([QUALITY_LIVE]);
				final reported = new CliFailure(failure.code,
					"the plugin that "
					+ buildId
					+ " published runs on the dev site but fails the PHP quality gate, which wphx dev runs after publishing: "
					+ failure.message,
					5, "format-and-static-check", null, remediations);
				qualityFailure = {
					stage: stage,
					code: failure.code,
					findings: failure.message,
					remediations: remediations,
					buildId: buildId
				};
				pendingQuality = null;
				events.attention(reported, attempt.profileId(), buildId);
		}
	}

	/** While the live PHP fails the gate, say so again after each build, so that the warning is not lost in scrollback. */
	function repeatQualityFailure(attempt:ProjectContext, buildId:String):Void {
		final failing = qualityFailure;
		if (failing == null || failing.stage != livePhpStage) {
			return;
		}
		events.attention(new CliFailure(failing.code,
			"the live plugin still fails the PHP quality gate (first reported after "
			+ failing.buildId
			+ "): "
			+ findingSummary(failing.findings), 5,
			"format-and-static-check", null, failing.remediations),
			attempt.profileId(), buildId);
	}

	/**
		The findings of a failing gate's transcript, whose lines the failure
		joins with " | ": the tool that failed and its first five `file:line:`
		lines. PHPStan writes advice after its findings, so the end of the
		transcript does not hold them. Without such lines, the start of the
		transcript.
	**/
	static function findingSummary(transcript:String):String {
		final segments = transcript.split(" | ");
		final position = ~/:[0-9]+:/;
		final findings = [for (segment in segments) if (position.match(segment)) StringTools.trim(segment)];
		if (findings.length == 0) {
			return transcript.length > 400 ? transcript.substr(0, 400) + "..." : transcript;
		}
		final first = segments[0];
		final failedAt = first.indexOf(" failed");
		final tool = failedAt > 0 ? ~/^WPHX[0-9]{4} /.replace(first.substr(0, failedAt + " failed".length), "") + ": " : "";
		return tool + findings.slice(0, 5).join(" | ") + (findings.length > 5 ? " | and " + (findings.length - 5) + " more" : "");
	}

	function retain(attempt:ProjectContext, buildId:String, mode:String, failure:CliFailure):Void {
		events.diagnostic(failure, attempt.profileId(), buildId);
		if (lastManifestDigest == null) {
			lastManifestDigest = safeManifestDigest(attempt);
		}
		if (lastManifestDigest != null) {
			emitRetained(attempt, buildId, mode, attempt.fingerprint(), "build failed before publication; the exact last-good manifest remains live");
		}
	}

	function emitRetained(attempt:ProjectContext, buildId:String, mode:String, fingerprint:String, reason:String):Void {
		if (lastManifestDigest == null) {
			return;
		}
		events.emit("build-retained", "ownership-publish", "retained", CliJson.object([
			"mode" => CliJson.text(mode),
			"buildId" => CliJson.text(buildId),
			"fingerprint" => CliJson.text(fingerprint),
			"retainedManifestDigest" => CliJson.text(lastManifestDigest),
			"reason" => CliJson.text(reason)
		]));
	}

	function finishAttempt(attempt:ProjectContext, pendingDelayMs:Int = 0):Void {
		final read = PluginCompilationRegistry.takeExternPhp(attempt.bootstrap.root);
		if (read != null) {
			externPhp = read;
		}
		watcher.follow([for (path in externPhp.keys()) path]);
		try {
			watcher.inputsRead();
			final latest = ProjectLoader.resolve(ProjectLoader.discover(attempt.bootstrap.root), invocation.profile);
			readFailure = null;
			if (watcher.refresh(latest, true)) {
				// A save made from the read above until the changed subscriptions report events may have raised no event.
				watcher.whenLive(checkInputs);
			}
			if (latest.fingerprint() != attempt.fingerprint()) {
				for (path in changedPaths(attempt, latest)) {
					pending.set(path, true);
				}
			} else {
				context = latest;
				if (reinstalled(latest)) {
					pending.set(ProjectPackages.INSTALL_RECORD, true);
				}
			}
		} catch (_:Exception) {
			// The inputs no longer resolve, so they changed during the build: build them as a change, so that flush reports the problem.
			pending.set("wordpress-hx.json", true);
			try {
				// The read failed: the digests of `attempt` are not what the inputs hold now.
				if (watcher.refresh(attempt, false)) {
					watcher.whenLive(checkInputs);
				}
			} catch (_:Exception) {}
		}
		for (path in changedExternPhp()) {
			// Saved after the build read it, perhaps before anything followed it.
			pending.set(path, true);
		}
		building = false;
		schedulePending(pendingDelayMs);
	}

	/** The `externPhp` files whose bytes are not those that the last build read. */
	function changedExternPhp():Array<String> {
		return [
			for (path => sha256 in externPhp)
				if (ExternPhpFile.digest(context.bootstrap.root, path) != sha256) path
		];
	}

	/**
		Read the effective inputs again once changed watch subscriptions report
		events (WatchGraph.whenLive). Until then a save raises no event, so it
		would otherwise be lost until the next one. Also when the file-time
		check found a change that no read has covered (WatchGraph.checkTimes):
		a save whose event the platform's watcher lost or delays. A moved
		fingerprint is built as if the watcher had reported the change.
	**/
	function checkInputs():Void {
		// A running build reads the inputs again when it finishes (finishAttempt), and a reported change is read when it is built.
		if (shuttingDown || building || pending.keys().hasNext()) {
			return;
		}
		try {
			watcher.inputsRead();
			final latest = ProjectLoader.resolve(ProjectLoader.discover(context.bootstrap.root), invocation.profile);
			readFailure = null;
			// A directory that the watcher did not report needs its own subscription and check, or a file made in it
			// later is seen by neither. The file-time check also covers the time until a new subscription reports
			// events, so no event check (whenLive) is started here: on macOS each one closes the previous check's
			// subscription, which blocks until fseventsd has restarted its stream.
			watcher.refresh(latest, true);
			if (latest.fingerprint() != context.fingerprint()) {
				for (path in changedPaths(context, latest)) {
					pending.set(path, true);
				}
				schedulePending();
			} else if (reinstalled(latest)) {
				pending.set(ProjectPackages.INSTALL_RECORD, true);
				schedulePending();
			}
		} catch (failure:CliFailure) {
			inputsBroken(failure.message);
		} catch (_:Exception) {
			inputsBroken(internalFailure().message);
		}
	}

	/** Whether npm installed packages since the last build began; a first `npm install` or an `npm ci` changes no effective input. */
	function reinstalled(attempt:ProjectContext):Bool {
		final installed = ProjectPackages.installed(attempt);
		return installed != null && installed != builtInstall;
	}

	/**
		A read by checkInputs failed. A save that broke the project may have
		raised no event: build it as a change, so that flush reports the
		problem, unless the last read already failed the same way and was
		reported (an editor's temporary file in a watched folder would repeat
		the report).
	**/
	function inputsBroken(message:String):Void {
		if (readFailure == message) {
			return;
		}
		readFailure = message;
		pending.set("wordpress-hx.json", true);
		schedulePending();
	}

	/** A fresh save restarts the debounce. Draining queued work after a build must respect a timer already running. */
	function schedulePending(delayMs:Int = 0):Void {
		if (shuttingDown || !pending.keys().hasNext()) {
			return;
		}
		if (debounce != null) {
			if (delayMs == 0) {
				return;
			}
			debounce.stop();
		}
		debounce = Timer.delay(flush, delayMs);
	}

	function drainPending():Array<String> {
		final result = [for (path in pending.keys()) path];
		pending.clear();
		result.sort(compareText);
		return result;
	}

	function emitChanges(paths:Array<String>):Void {
		events.emit("change-detected", "watching", "running", CliJson.object([
			"changedPaths" => CliJson.texts(paths),
			"coalescedChanges" => CliJson.number(paths.length)
		]));
	}

	function watcherProblem(message:String):Void {
		warning(message + "; watcher subscriptions will be refreshed on the next graph pass");
		changed("wordpress-hx.json");
	}

	function warning(message:String):Void {
		final failure = new CliFailure("WPHX2100", message, 7, "compiler-server", null, [
			"The development loop remains correct with direct compilation; run wphx doctor before the next session."
		]);
		events.diagnostic(failure, context.profileId(), null, "warning");
	}

	/** The compile server returned a result that a direct compile contradicts; ManagedCompiler drops it. */
	function serverWrong(message:String):Void {
		final failure = new CliFailure("WPHX2104", message, 7, "compiler-server", null, [
			"No action required: the build continues directly and the next build starts a new compile server. Report it if it happens again."
		]);
		events.diagnostic(failure, context.profileId(), null, "warning");
	}

	/** An information line about the compile server: the build is the same, only slower than it could be. */
	function note(message:String):Void {
		final information = new CliFailure("WPHX2103", message, 0, "compiler-server", null, [
			"Builds are the same. For faster requests on macOS or Linux, install Lix with npm (`npm install --global lix`), which links `haxe` to the Lix shim."
		]);
		events.diagnostic(information, context.profileId(), null, "info");
	}

	function emitCompilerReady(serverContext:ProjectContext):Void {
		final snapshot = EffectiveInputSnapshot.from(serverContext);
		events.emit("compiler-server-ready", "compiler-server", "ready", CliJson.object([
			"serviceId" => CliJson.text("compiler"),
			"serviceKind" => CliJson.text("compiler"),
			"processOwnership" => CliJson.text("owned"),
			"serverCompatibilityDigest" => CliJson.text(snapshot.compilerCompatibilityDigest)
		]));
	}

	function onSigint():Void {
		shutdown("SIGINT", 130);
	}

	function onSigterm():Void {
		shutdown("SIGTERM", 143);
	}

	function onSigbreak():Void {
		shutdown("SIGBREAK", 130);
	}

	function onSighup():Void {
		shutdown("SIGHUP", 129);
	}

	/** The output cannot be written any more: stop as on SIGHUP, which a closed terminal also sends. */
	function outputClosed(_:js.lib.Error):Void {
		shutdown("output closed", 129);
	}

	function shutdown(signal:String, exitCode:Int):Void {
		if (shuttingDown) {
			// Ctrl-C (or SIGTERM) again: stop without waiting. A hangup or a failed write changes nothing.
			if (signal == "SIGINT" || signal == "SIGTERM" || signal == "SIGBREAK") {
				forceExit(signal, exitCode);
			}
			return;
		}
		shuttingDown = true;
		final stop = stopBuild;
		if (stop != null) {
			stopBuild = null;
			stop(signal);
		}
		if (debounce != null) {
			debounce.stop();
			debounce = null;
		}
		watcher.close();
		stoppingTypingCheck = typingCheck;
		cancelTypingCheck();
		final running = qualityRun;
		if (running != null) {
			stoppingQuality = running;
			running.cancel();
			qualityRun = null;
		}
		events.emit("shutdown-started", "shutdown", "interrupted", CliJson.object(["mode" => CliJson.text("shutdown"), "reason" => CliJson.text(signal)]));
		final ownedCompiler = compiler.ownsServer();
		var waiting = 2;
		final stopped = () -> {
			waiting--;
			if (waiting > 0 || forced) {
				return;
			}
			if (ownedCompiler) {
				events.emit("service-stopped", "shutdown", "stopped", CliJson.object([
					"serviceId" => CliJson.text("compiler"),
					"serviceKind" => CliJson.text("compiler"),
					"processOwnership" => CliJson.text("owned")
				]));
			}
			events.emit("command-completed", "command", "interrupted", CliJson.object([
				"exitCode" => CliJson.number(exitCode),
				"reason" => CliJson.text(signal + " handled; all owned development processes stopped")
			]));
			final nodeProcess = NodeGlobals.process();
			nodeProcess.removeListener(sigintEvent, onSigint);
			nodeProcess.removeListener(sigtermEvent, onSigterm);
			nodeProcess.removeListener(sighupEvent, onSighup);
			if (nodeProcess.platform == "win32") {
				nodeProcess.removeListener(sigbreakEvent, onSigbreak);
			}
			nodeProcess.exitCode = exitCode;
			active = null;
			// Once nothing is left to do (the stopped quality gate's cleanup included) and the events are written: exit
			// without Node's closing of each watch subscription, which on macOS waits for fseventsd (WatchGraph.close).
			nodeProcess.once(beforeExitEvent, (_:Int) -> nodeProcess.exit(exitCode));
		};
		// At the same time: the services can wait for a graceful stop (up to 3 s) or for `docker compose down`, and a
		// supervisor's signal to the process group of wphx dev does not reach the compile server's own group.
		compiler.shutdown(stopped);
		services.shutdown(stopped);
	}

	/**
		Ctrl-C (or SIGTERM) while the shutdown waits, for example for a
		service's graceful stop or for `docker compose down`: every owned
		process gets SIGKILL at once (the compile server's process group, each
		service's process tree, the background PHP quality gate and typing
		check), wphx dev says what may still run, and exits once its output is
		written.
	**/
	function forceExit(signal:String, exitCode:Int):Void {
		if (forced) {
			return;
		}
		forced = true;
		final left = services.forceStop();
		compiler.forceStop();
		final quality = stoppingQuality;
		if (quality != null) {
			quality.kill();
		}
		final check = stoppingTypingCheck;
		if (check != null) {
			check.kill();
		}
		final stopped = signal + " during the shutdown: wphx dev stopped its processes at once (SIGKILL), without waiting for the shutdown to finish; ";
		events.diagnostic(new CliFailure("WPHX2106",
			stopped + (left.length == 0 ? "nothing that it started still runs" : "what may still run: " + left.join("; ")), exitCode, "shutdown", null, [
				left.length == 0 ? "No action required." : "Run the command given for each, or start wphx dev again in this project."
			]), context.profileId(), null, "warning");
		events.emit("command-completed", "command", "interrupted", CliJson.object([
			"exitCode" => CliJson.number(exitCode),
			"reason" => CliJson.text(signal + " during the shutdown handled; owned development processes stopped without waiting")
		]));
		final nodeProcess = NodeGlobals.process();
		nodeProcess.exitCode = exitCode;
		// A pipe may still hold the events above (stdout) or the warning (stderr, without --json): exit once both are
		// written, or after a second.
		var unwritten = 2;
		final written = () -> {
			unwritten--;
			if (unwritten == 0) {
				nodeProcess.exit(exitCode);
			}
		};
		nodeProcess.stdout.write("", written);
		nodeProcess.stderr.write("", written);
		Timer.delay(() -> nodeProcess.exit(exitCode), 1000);
	}

	function nextBuildId():String {
		buildSequence++;
		return "dev-build-" + StringTools.lpad(Std.string(buildSequence), "0", 6);
	}

	static function safeManifestDigest(context:ProjectContext):Null<String> {
		try {
			return BuildPublisher.currentManifestDigest(context);
		} catch (_:Exception) {
			return null;
		}
	}

	static function changedPaths(before:ProjectContext, after:ProjectContext, fallback:Bool = true):Array<String> {
		final oldFiles = EffectiveInputSnapshot.from(before).files;
		final newFiles = EffectiveInputSnapshot.from(after).files;
		final changed:Map<String, Bool> = [];
		for (path => digest in oldFiles) {
			if (!newFiles.exists(path) || newFiles.get(path) != digest) {
				changed.set(path, true);
			}
		}
		for (path => digest in newFiles) {
			if (!oldFiles.exists(path) || oldFiles.get(path) != digest) {
				changed.set(path, true);
			}
		}
		if (fallback && !changed.keys().hasNext()) {
			changed.set("wordpress-hx.json", true);
		}
		final result = [for (path in changed.keys()) path];
		result.sort(compareText);
		return result;
	}

	function prepareServicePlan(attempt:ProjectContext):Void {
		if (invocation.services != "none") {
			DevelopmentPlanReader.prepare(attempt);
		}
	}

	function reconcileServices(attempt:ProjectContext, buildId:String, reload:Bool, callback:Void->Void):Void {
		if (invocation.services == "none") {
			if (reload) {
				events.stageSkipped("watching", "published generation has no admitted reload adapter", "rebuild");
			}
			callback();
			return;
		}
		try {
			final project = DevelopmentProject.from(attempt);
			final plan = DevelopmentPlanReader.load(attempt, project);
			services.reconcile(project, plan, failure -> {
				if (failure != null) {
					events.diagnostic(failure, attempt.profileId(), buildId);
				} else if ((reload || services.pluginBehind()) && services.serviceCount() > 0) {
					final unpublished = services.requestReloads();
					if (unpublished != null) {
						events.diagnostic(unpublished, attempt.profileId(), buildId);
					}
				} else if (reload) {
					events.stageSkipped("watching", "published generation has no admitted reload adapter", "rebuild");
				}
				callback();
			});
		} catch (failure:CliFailure) {
			events.diagnostic(failure, attempt.profileId(), buildId);
			callback();
		} catch (_:Exception) {
			events.diagnostic(internalFailure(), attempt.profileId(), buildId);
			callback();
		}
	}

	function serviceFatal(failure:CliFailure):Void {
		events.diagnostic(failure, context.profileId(), null);
		shutdown("service failure", failure.exitCode);
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : left > right ? 1 : 0;
	}

	static function internalFailure():CliFailure {
		return new CliFailure("WPHX9001", "unexpected internal development-loop failure", 70, "watching", null, [
			"Stop the loop, run wphx doctor, and report the redacted event stream if the failure repeats."
		]);
	}
}
