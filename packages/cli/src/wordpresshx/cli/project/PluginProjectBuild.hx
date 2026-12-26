package wordpresshx.cli.project;

import wordpresshx.cli.CliEventStream;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.CliJson;
import wordpresshx.cli.project.PluginBuildPublisher.PluginGenerationChange;
import wordpresshx.cli.project.PluginEditorBuild.PluginEditorCompilation;
import wordpresshx.cli.project.PluginPhpQuality.PluginPhpQualityPlan;
import wordpresshx.plan.PluginPlan;

/** Complete stages after Haxe has collected one typed plugin definition. */
class PluginProjectBuild {
	static inline final QUALITY_PASSED = "pinned lint, formatter, WPCS, compatibility, PHPStan, symbol, and autoload gates passed";
	static inline final QUALITY_REUSED = "reused the last passing PHP quality result (same generated PHP, policy, tools, PHP and wphx)";
	static inline final BUNDLE_REUSED = " (same generated TSX, bundler and files read)";
	static inline final QUALITY_DEFERRED = "; wphx dev runs the full PHP quality gate after publishing";
	static inline final UNCHANGED = "unchanged: the plugin files, ZIP, plan and emission record are the live generation's bytes, so nothing was written";

	public static function finish(context:ProjectContext, plan:PluginPlan, events:CliEventStream, mode:String, buildId:String, publish:Bool, dryRun:Bool,
			generation:Int, development:Bool):Null<Void->ProjectBuildResult> {
		final editor = PluginCompilationRegistry.editor(context.bootstrap.root);
		try {
			final result = run(context, plan, editor, events, mode, buildId, publish, dryRun, generation, development);
			PluginCompilationRegistry.discardEditor(context.bootstrap.root);
			return result;
		} catch (failure:haxe.Exception) {
			PluginCompilationRegistry.discardEditor(context.bootstrap.root);
			throw failure;
		} catch (failure:js.lib.Error) {
			PluginCompilationRegistry.discardEditor(context.bootstrap.root);
			throw failure;
		}
	}

	static function run(context:ProjectContext, plan:PluginPlan, editor:Null<PluginEditorCompilation>, events:CliEventStream, mode:String, buildId:String,
			publish:Bool, dryRun:Bool, generation:Int, development:Bool):Null<Void->ProjectBuildResult> {
		final payload = () -> CliJson.object(["mode" => CliJson.text(mode), "buildId" => CliJson.text(buildId)]);
		final reason = (text:String) -> CliJson.object([
			"mode" => CliJson.text(mode),
			"buildId" => CliJson.text(buildId),
			"reason" => CliJson.text(text)
		]);
		events.stageStarted(ProjectBuild.STAGES[1], payload());
		final php = PluginEmitter.emitPhp(context, plan, editor == null ? [] : editor.blocks);
		final externPhp = ExternPhpFile.read(context, plan.externPhp);
		final phpEmission = PluginEmitter.assemble(plan, php, externPhp, [], []);
		events.stageCompleted(ProjectBuild.STAGES[1], reason("structured public PHP bootstrap emitted from the typed plugin plan"));
		if (editor == null) {
			final views = PluginEditorBuild.editorModules(context);
			if (views.length > 0) {
				// Only the blocks and editor entries of WordPress.plugin reach the editor script.
				events.diagnostic(new CliFailure("WPHX3507",
					"the editor package " + PluginEditorBuild.editorPackage(context) +
					" has Haxe modules, but WordPress.plugin declares no blocks and no editor entries, so no editor script is built from them",
					0, ProjectBuild.STAGES[2], views[0], [
						"List a block in WordPress.plugin({blocks: [...]}) or an Editor.sidebar, Editor.store or Editor.onLoad entry in WordPress.plugin({editor: [...]}) that uses them, or remove them."
					]), context.profileId(), buildId, "warning");
			}
			events.stageSkipped(ProjectBuild.STAGES[2], "plugin declares no blocks and no editor entries", mode);
		} else {
			events.stageStarted(ProjectBuild.STAGES[2], payload());
			// The derived names are what posts store, so the build names each block it registers.
			events.stageCompleted(ProjectBuild.STAGES[2], reason(editorSummary(plan, editor)));
		}
		events.stageStarted(ProjectBuild.STAGES[3], payload());
		PluginBuildPublisher.plan(context, phpEmission);
		events.stageCompleted(ProjectBuild.STAGES[3], payload());
		events.stageStarted(ProjectBuild.STAGES[4], payload());
		// Only a build that may publish keeps the gate's cache in the project: check and dry runs write nothing there.
		final publishing = publish && !dryRun;
		final qualityPlan = development
			&& publishing ? PluginPhpQuality.planForDevelopment(context, phpEmission) : Checked(PluginPhpQuality.validate(context, phpEmission, publishing));
		final quality:Null<PluginPhpQualityResult> = switch qualityPlan {
			case Checked(checked):
				events.stageCompleted(ProjectBuild.STAGES[4], CliJson.object([
					"mode" => CliJson.text(mode),
					"buildId" => CliJson.text(buildId),
					"reason" => CliJson.text(checked.reused ? QUALITY_REUSED : QUALITY_PASSED),
					"policySha256" => CliJson.text(checked.policySha256),
					"reportSha256" => CliJson.text(checked.reportSha256)
				]), checked.reused ? QUALITY_REUSED : null);
				checked;
			case Deferred(deferred):
				final summary = "php -l passed for "
					+ deferred.lintedFiles
					+ " changed PHP file"
					+ (deferred.lintedFiles == 1 ? "" : "s")
					+ QUALITY_DEFERRED;
				events.stageCompleted(ProjectBuild.STAGES[4], reason(summary), summary);
				null;
		};
		final deferredQuality = switch qualityPlan {
			case Deferred(deferred): deferred;
			case Checked(_): null;
		};
		final phpStage = PluginPhpQuality.stageIdentity(phpEmission);
		final emission = if (editor == null) {
			events.stageSkipped(ProjectBuild.STAGES[5], "plugin declares no blocks and no editor entries", mode);
			phpEmission;
		} else {
			events.stageStarted(ProjectBuild.STAGES[5], payload());
			final built = PluginEditorBuild.bundle(context, editor);
			final bundled = (editor.blockScript ? [PluginEditorBuild.EDITOR_SCRIPT] : [])
				.concat(editor.extensionsScript ? [PluginEditorBuild.EXTENSIONS_SCRIPT] : [])
				.concat(editor.viewScript ? [PluginEditorBuild.VIEW_SCRIPT] : [])
				.filter(script -> built.reused.indexOf(script) < 0);
			final outcomes:Array<String> = [];
			if (bundled.length > 0) {
				outcomes.push("@wordpress/scripts bundled " + bundled.join(" and ") + " with their asset files");
			}
			if (built.reused.length > 0) {
				outcomes.push("reused the last bundle of " + built.reused.join(" and ") + BUNDLE_REUSED);
			}
			final summary = outcomes.join("; ");
			events.stageCompleted(ProjectBuild.STAGES[5], reason(summary), built.reused.length > 0 ? summary : null);
			PluginEmitter.assemble(plan, php, externPhp, built.files, built.licenses).withSourceMaps(built.sourceMaps);
		};
		events.stageStarted(ProjectBuild.STAGES[6], payload());
		if (editor != null) {
			// metadata-emission planned the PHP files; plan the complete generation with the block files too.
			PluginBuildPublisher.plan(context, emission, ProjectBuild.STAGES[6]);
		}
		assertInputsStable(context);
		events.stageCompleted(ProjectBuild.STAGES[6], payload());
		if (dryRun) {
			events.emit("dry-run-planned", ProjectBuild.STAGES[6], "passed", CliJson.object([
				"mode" => CliJson.text("dry-run"),
				"buildId" => CliJson.text(buildId),
				"fingerprint" => CliJson.text(context.fingerprint()),
				"reason" => CliJson.text("complete plugin generation validated in memory; live tree unchanged")
			]));
			events.stageSkipped(ProjectBuild.STAGES[7], "dry-run has no publication authority", "dry-run");
			return null;
		}
		if (!publish) {
			events.stageSkipped(ProjectBuild.STAGES[7], "check validates the complete plugin generation without publication authority", mode);
			return null;
		}
		return () -> {
			events.stageStarted(ProjectBuild.STAGES[7], payload());
			// Only a `wphx dev` rebuild compares with the live generation: its first
			// build, `wphx build` and `check` publish as before.
			final change = mode == "rebuild" ? PluginBuildPublisher.compareWithLive(context, emission) : PluginFilesChanged;
			switch change {
				case Unchanged(liveDigest):
					if (quality != null) {
						PluginPhpQuality.remember(context, quality);
					}
					events.stageCompleted(ProjectBuild.STAGES[7], reason(UNCHANGED));
					events.emit("build-published", ProjectBuild.STAGES[7], "passed", CliJson.object([
						"mode" => CliJson.text(mode),
						"buildId" => CliJson.text(buildId),
						"fingerprint" => CliJson.text(context.fingerprint()),
						"generation" => CliJson.number(generation),
						"manifestDigest" => CliJson.text(liveDigest),
						"reason" => CliJson.text("unchanged")
					]));
					return {
						manifestDigest: liveDigest,
						outcome: "unchanged",
						reload: false,
						deferredQuality: deferredQuality,
						phpStage: phpStage,
						commentBlind: true
					};
				case _:
			}
			final publication = PluginBuildPublisher.publish(context, emission, quality);
			if (quality != null) {
				PluginPhpQuality.remember(context, quality);
			}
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
				reload: change.match(PluginFilesChanged),
				deferredQuality: deferredQuality,
				phpStage: phpStage,
				commentBlind: true
			};
		};
	}

	/**
		What the editor compile typed, with the names it registers: WordPress
		stores block names in posts and the sidebar names in each user's
		editor preferences, so the build names both.
	**/
	static function editorSummary(plan:PluginPlan, editor:PluginEditorCompilation):String {
		final parts:Array<String> = [];
		if (editor.blocks.length > 0) {
			parts.push("the editor views and block.json of the blocks " + [for (block in editor.blocks) block.name].join(", "));
		}
		if (plan.editor.length > 0) {
			parts.push("the editor entries " + [for (entry in plan.editor) entry.kind + " " + entry.name].join(", "));
		}
		return "Genes typed " + parts.join(", and ");
	}

	static function assertInputsStable(context:ProjectContext):Void {
		final latest = ProjectLoader.resolve(ProjectLoader.discover(context.bootstrap.root), context.profileId());
		if (latest.fingerprint() != context.fingerprint()) {
			throw new wordpresshx.cli.CliFailure("WPHX2200", "effective inputs changed while the plugin build was running", 5, "artifact-validation", null, [
				"Save the remaining edits; wphx dev will coalesce them into the next complete generation."
			]);
		}
	}
}
