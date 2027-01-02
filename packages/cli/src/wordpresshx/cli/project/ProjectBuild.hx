package wordpresshx.cli.project;

import wordpresshx.cli.CliEventStream;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.CliJson;
import wordpresshx.cli.ownership.OwnershipContract.OwnershipManifest;
import wordpresshx.cli.setup.InstalledTools;

/** One complete, input-stable build transaction shared by bounded and watch commands. **/
class ProjectBuild {
	public static final STAGES = [
		"haxe-typing-and-plan",
		"php-emission",
		"browser-emission",
		"metadata-emission",
		"format-and-static-check",
		"asset-build",
		"artifact-validation",
		"ownership-publish"
	];

	static inline final COMMENTS_ONLY = "only line comments changed since the live generation; nothing to compile";

	/** Whether this process has reported a Node or npm outside the supported range (WPHX1018). */
	static var toolchainWarned = false;

	/**
		Everything of a build before its publication. The result publishes it:
		`wphx build` calls it at once, and `wphx dev` once Node has handled a
		Ctrl-C that waits (DevEngine.beforePublication). It is null for a check
		and a dry run, which publish nothing.

		`development`: a `wphx dev` build, which runs only `php -l` on changed PHP
		before publishing and leaves the full PHP quality gate to run after it
		(see `PluginPhpQuality.planForDevelopment`).
	**/
	public static function prepare(context:ProjectContext, events:CliEventStream, mode:String, buildId:String, compile:ProjectContext->Array<CliFailure>,
			publish:Bool, dryRun:Bool, generation:Int, development:Bool = false):Null<Void->ProjectBuildResult> {
		preflight(context, events, buildId, publish);
		final stagePayload = () -> CliJson.object(["mode" => CliJson.text(mode), "buildId" => CliJson.text(buildId)]);
		events.stageStarted(STAGES[0], stagePayload());
		if (publish) {
			// Before the compile, so that an editor has the current configuration also when the compile fails.
			IdeConfiguration.write(context);
		}
		for (warning in compile(context)) {
			events.diagnostic(warning, context.profileId(), buildId, "warning");
		}
		events.stageCompleted(STAGES[0], stagePayload());
		final pluginPlan = PluginCompilationRegistry.get(context.bootstrap.root);
		if (pluginPlan != null) {
			return PluginProjectBuild.finish(context, pluginPlan, events, mode, buildId, publish, dryRun, generation, development);
		}
		final themePlan = PluginCompilationRegistry.theme(context.bootstrap.root);
		if (themePlan != null) {
			return ThemeProjectBuild.finish(context, themePlan, events, mode, buildId, publish, dryRun, generation, development);
		}
		events.stageSkipped(STAGES[1], "no PHP target producer is registered in the current build graph", mode);
		events.stageSkipped(STAGES[2], "no browser target producer is registered in the current build graph", mode);
		events.stageStarted(STAGES[3], stagePayload());
		final plannedManifest = BuildPublisher.plan(context);
		events.stageCompleted(STAGES[3], stagePayload());
		events.stageStarted(STAGES[4], stagePayload());
		events.stageCompleted(STAGES[4], stagePayload());
		events.stageSkipped(STAGES[5], "no asset target producer is registered in the current build graph", mode);
		events.stageStarted(STAGES[6], stagePayload());
		assertInputsStable(context);
		events.stageCompleted(STAGES[6], stagePayload());
		if (dryRun) {
			events.emit("dry-run-planned", STAGES[6], "passed", CliJson.object([
				"mode" => CliJson.text("dry-run"),
				"buildId" => CliJson.text(buildId),
				"fingerprint" => CliJson.text(context.fingerprint()),
				"reason" => CliJson.text("complete staged action plan validated; live tree unchanged")
			]));
			events.stageSkipped(STAGES[7], "dry-run has no publication authority", "dry-run");
			return null;
		}
		if (!publish) {
			events.stageSkipped(STAGES[7], "check validates the complete stage without publication authority", mode);
			return null;
		}
		return () -> {
			events.stageStarted(STAGES[7], stagePayload());
			final publication = BuildPublisher.publish(context);
			final manifestDigest = ProjectContract.string(publication.manifest, "manifestDigest", "published ownership manifest");
			events.stageCompleted(STAGES[7], CliJson.object([
				"mode" => CliJson.text(mode),
				"buildId" => CliJson.text(buildId),
				"reason" => CliJson.text(publication.outcome)
			]));
			events.emit("build-published", STAGES[7], "passed", CliJson.object([
				"mode" => CliJson.text(mode),
				"buildId" => CliJson.text(buildId),
				"fingerprint" => CliJson.text(context.fingerprint()),
				"generation" => CliJson.number(generation),
				"manifestDigest" => CliJson.text(manifestDigest)
			]));
			return {
				manifestDigest: manifestDigest,
				outcome: publication.outcome,
				reload: true,
				deferredQuality: null,
				phpStage: null,
				commentBlind: false
			};
		};
	}

	/**
		A `wphx dev` rebuild of a save that changed only the text of line
		comments since the live generation (CommentBlindInputs): every compile
		would read the same tokens, so the live generation is already what
		the build would publish. The checks of every build still run (the
		tools, and the published files against what wphx owns, WPHX1200);
		then nothing is compiled or written, and the build reports
		`build-published` with the reason `unchanged` and the detail
		`comments-only`. `pendingQuality` is the PHP quality gate of the live
		PHP that has no verdict yet, which runs again as after any build.

		The live generation must still be the one `wphx dev` published
		(`liveManifestDigest`): another command, such as `wphx clean` or
		`wphx build`, may have replaced it with other owned bytes, which the
		checks accept. Then nothing is reported and the result is null, and
		the caller builds as usual.
	**/
	public static function commentsOnly(context:ProjectContext, events:CliEventStream, buildId:String, generation:Int, liveManifestDigest:String,
			livePhpStage:Null<String>, pendingQuality:Null<DeferredPhpQuality>):Null<ProjectBuildResult> {
		final live = preflight(context, events, buildId, true);
		if (live == null || live.manifestDigest != liveManifestDigest) {
			return null;
		}
		events.stageSkipped(STAGES[0], COMMENTS_ONLY, "rebuild");
		events.emit("build-published", STAGES[7], "passed", CliJson.object([
			"mode" => CliJson.text("rebuild"),
			"buildId" => CliJson.text(buildId),
			"fingerprint" => CliJson.text(context.fingerprint()),
			"generation" => CliJson.number(generation),
			"manifestDigest" => CliJson.text(liveManifestDigest),
			"reason" => CliJson.text("unchanged"),
			"detail" => CliJson.text("comments-only")
		]));
		return {
			manifestDigest: liveManifestDigest,
			outcome: "unchanged",
			reload: false,
			deferredQuality: pendingQuality,
			phpStage: livePhpStage,
			commentBlind: true
		};
	}

	/**
		What every build checks first: `wphx setup` has run, an interrupted
		publication is recovered, then the tools and the owned files are checked. Returns the
		live ownership manifest, whose files hold exactly their recorded bytes,
		or null when nothing is published.
	**/
	static function preflight(context:ProjectContext, events:CliEventStream, buildId:String, publish:Bool):Null<OwnershipManifest> {
		InstalledTools.require();
		if (publish) {
			BuildPublisher.recover(context);
		}
		final diagnosis = Doctor.inspect(context);
		if (!diagnosis.passed) {
			final failed = [for (check in diagnosis.checks) if (check.status == "failed") check];
			throw new CliFailure("WPHX1200", "a build cannot start: " + [for (check in failed) check.id + ": " + check.actual].join("; "),
				diagnosis.exitStatus, "configuration", null, [for (check in failed) check.remediation]);
		}
		// A Node or npm outside the supported range runs, with one warning per
		// process: once for `wphx build` or `check`, once per `wphx dev` session,
		// even when its first builds fail.
		if (!toolchainWarned) {
			final warnings = [for (check in diagnosis.checks) if (check.warning != null) check];
			if (warnings.length > 0) {
				toolchainWarned = true;
				events.diagnostic(new CliFailure("WPHX1018", [for (check in warnings) check.warning].join(", and ") + "; the command continues.", 0,
					"configuration", null, [warnings[0].remediation]),
					context.profileId(), buildId, "warning");
			}
		}
		return OwnershipPreflight.inspect(context);
	}

	static function assertInputsStable(context:ProjectContext):Void {
		final latest = ProjectLoader.resolve(ProjectLoader.discover(context.bootstrap.root), context.profileId());
		if (latest.fingerprint() != context.fingerprint()) {
			throw new CliFailure("WPHX2200", "effective inputs changed while the build was running", 5, "artifact-validation", null, [
				"Save the remaining edits; wphx dev will coalesce them into the next complete generation."
			]);
		}
	}
}
