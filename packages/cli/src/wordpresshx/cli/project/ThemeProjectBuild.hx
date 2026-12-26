package wordpresshx.cli.project;

import wordpresshx.cli.CliEventStream;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.CliJson;
import wordpresshx.plan.ThemePlan;

/**
	The stages after Haxe has collected one typed theme definition and
	reflaxe.php has compiled its markup package: the theme's files, the PHP
	quality gate, and publication of the theme folder and ZIP through the
	same ownership transaction as a plugin's.
**/
class ThemeProjectBuild {
	public static function finish(context:ProjectContext, plan:ThemePlan, events:CliEventStream, mode:String, buildId:String, publish:Bool, dryRun:Bool,
			generation:Int, development:Bool):Null<Void->ProjectBuildResult> {
		final payload = () -> CliJson.object(["mode" => CliJson.text(mode), "buildId" => CliJson.text(buildId)]);
		final reason = (text:String) -> CliJson.object([
			"mode" => CliJson.text(mode),
			"buildId" => CliJson.text(buildId),
			"reason" => CliJson.text(text)
		]);
		final markup = PluginCompilationRegistry.markup(context.bootstrap.root);
		if (markup == null) {
			throw new CliFailure("WPHX5200", "the theme's markup package was not compiled", 6, "php-emission");
		}
		events.stageStarted(ProjectBuild.STAGES[1], payload());
		final emission = ThemeEmitter.emit(context, plan, markup);
		events.stageCompleted(ProjectBuild.STAGES[1], reason("classic theme templates, shell and setup emitted from the typed theme plan"));
		events.stageSkipped(ProjectBuild.STAGES[2], "a theme has no browser code", mode);
		events.stageStarted(ProjectBuild.STAGES[3], payload());
		PluginBuildPublisher.plan(context, emission);
		events.stageCompleted(ProjectBuild.STAGES[3], payload());
		events.stageStarted(ProjectBuild.STAGES[4], payload());
		final publishing = publish && !dryRun;
		final quality = PluginPhpQuality.validate(context, emission, publishing);
		events.stageCompleted(ProjectBuild.STAGES[4], CliJson.object([
			"mode" => CliJson.text(mode),
			"buildId" => CliJson.text(buildId),
			"reason" =>
			CliJson.text(quality.reused ? "reused the last passing PHP quality result" : "pinned lint, formatter, WPCS, compatibility, PHPStan, symbol, and autoload gates passed"),
			"policyDigest" => CliJson.text(quality.policySha256),
			"reportDigest" => CliJson.text(quality.reportSha256)
		]));
		events.stageSkipped(ProjectBuild.STAGES[5], plan.stylesheet == null ? "the theme has no stylesheet" : "the theme's stylesheet is copied as it is",
			mode);
		events.stageStarted(ProjectBuild.STAGES[6], payload());
		assertInputsStable(context);
		events.stageCompleted(ProjectBuild.STAGES[6], payload());
		if (dryRun) {
			events.emit("dry-run-planned", ProjectBuild.STAGES[6], "passed", CliJson.object([
				"mode" => CliJson.text("dry-run"),
				"buildId" => CliJson.text(buildId),
				"fingerprint" => CliJson.text(context.fingerprint()),
				"reason" => CliJson.text("complete theme generation validated in memory; live tree unchanged")
			]));
			events.stageSkipped(ProjectBuild.STAGES[7], "dry-run has no publication authority", "dry-run");
			return null;
		}
		if (!publish) {
			events.stageSkipped(ProjectBuild.STAGES[7], "check validates the complete theme generation without publication authority", mode);
			return null;
		}
		return () -> {
			events.stageStarted(ProjectBuild.STAGES[7], payload());
			final publication = PluginBuildPublisher.publish(context, emission, quality);
			PluginPhpQuality.remember(context, quality);
			events.stageCompleted(ProjectBuild.STAGES[7], reason(publication.outcome));
			events.emit("build-published", ProjectBuild.STAGES[7], "passed", CliJson.object([
				"mode" => CliJson.text(mode),
				"buildId" => CliJson.text(buildId),
				"fingerprint" => CliJson.text(context.fingerprint()),
				"generation" => CliJson.number(generation),
				"manifestDigest" => CliJson.text(publication.manifestDigest)
			]));
			return {
				manifestDigest: publication.manifestDigest,
				outcome: publication.outcome,
				reload: true,
				deferredQuality: null,
				phpStage: PluginPhpQuality.stageIdentity(emission),
				commentBlind: false
			};
		};
	}

	static function assertInputsStable(context:ProjectContext):Void {
		final latest = ProjectLoader.resolve(ProjectLoader.discover(context.bootstrap.root), context.profileId());
		if (latest.fingerprint() != context.fingerprint()) {
			throw new CliFailure("WPHX2200", "effective inputs changed while the theme build was running", 5, "artifact-validation", null,
				["Save the remaining edits and build again."]);
		}
	}
}
