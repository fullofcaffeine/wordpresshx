package wordpresshx.cli.scaffold;

import js.node.Path;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.project.IdeConfiguration;
import wordpresshx.cli.project.ProjectLoader;
import wordpresshx.cli.scaffold.ScaffoldFile.ScaffoldFileAction;
import wordpresshx.cli.scaffold.ScaffoldRequest.ScaffoldKind;
import wordpresshx.cli.scaffold.ScaffoldRequest.ScaffoldMode;
import wordpresshx.cli.setup.InstalledTools;

/** User-facing project creation commands backed by a complete typed plan. */
class ScaffoldCommands {
	public static function run(arguments:Array<String>):Int {
		final request = ScaffoldArguments.parse(arguments);
		final plan = ScaffoldRenderer.plan(request, NodeGlobals.process().cwd());
		ScaffoldPublisher.preflight(plan);
		if (!request.dryRun) {
			ScaffoldPublisher.publish(plan);
			writeEditorConfiguration(plan);
		}
		if (request.json) {
			NodeGlobals.process().stdout.write(ScaffoldJson.document(plan.json(request.dryRun, !request.dryRun), false));
		} else {
			writeHuman(plan, request.dryRun);
		}
		return 0;
	}

	/** Machine-local, so not in the plan: an editor opened on the new project finds its configuration. **/
	static function writeEditorConfiguration(plan:ScaffoldPlan):Void {
		if (InstalledTools.setupIsDue()) {
			NodeGlobals.process().stderr.write("wphx: run `wphx setup` before the first build; it downloads, once for this computer, what a build runs\n");
			return;
		}
		try {
			IdeConfiguration.write(ProjectLoader.resolve(ProjectLoader.discover(plan.targetRoot)), true);
		} catch (failure:CliFailure) {
			// The scaffold is published; the first build reports the same problem, and writes the configuration once it is fixed.
			NodeGlobals.process()
				.stderr.write("wphx: the editor configuration was not written (" + failure.code + ": " + failure.message + "); wphx build writes it\n");
		} catch (_:haxe.Exception) {
			// A file system error's message names absolute paths, which wphx does not print (ADR-016).
			NodeGlobals.process().stderr.write("wphx: the editor configuration was not written; wphx build writes it\n");
		}
	}

	static function writeHuman(plan:ScaffoldPlan, dryRun:Bool):Void {
		final relative = Path.relative(NodeGlobals.process().cwd(), plan.targetRoot);
		final folder = relative == "" ? "this folder" : relative + "/";
		final changed = plan.files.filter(file -> file.action != Create);
		final lines = if (dryRun) {
			final command = (plan.mode == NewProject ? "new " : "init ") + plan.kindLabel();
			['Nothing was written. `wphx $command` would write in $folder:', ""].concat([
				for (file in plan.files)
					"  " + (file.action == Create ? "" : "(changed) ") + file.relativePath
			]);
		} else {
			final created = plan.files.length - changed.length;
			final added = changed.length == 0 ? "" : ", and lines added to " + changed.map(file -> file.relativePath).join(", ");
			final enter = relative == "" ? [] : ["  " + changeDirectory(relative)];
				[
					'Made the ${plan.kindLabel()} project ${plan.projectId} in $folder: $created new files$added.',
					"",
					"Next:"
				].concat(enter).concat(nextSteps(plan));
		}
		NodeGlobals.process().stdout.write(lines.join("\n") + "\n");
	}

	/** The selected folder can include spaces and punctuation even though a project slug cannot. */
	static function changeDirectory(relative:String):String {
		if (~/^[a-zA-Z0-9_][a-zA-Z0-9_.-]*$/.match(relative)) {
			return "cd " + relative;
		}
		if (NodeGlobals.process().platform == "win32") {
			return "Set-Location -LiteralPath '" + StringTools.replace(relative, "'", "''") + "'";
		}
		final path = StringTools.startsWith(relative, "-") ? "./" + relative : relative;
		return "cd " + haxe.SysTools.quoteUnixArg(path);
	}

	static function nextSteps(plan:ScaffoldPlan):Array<String> {
		final start = " starts in src/" + plan.entryPoint.split(".").join("/") + ".hx. README.md says what is where, and AGENTS.md teaches an AI agent.";
		final zip = "dist/" + plan.projectId + ".zip";
		return switch plan.kind {
			case Plugin: [
					"  wphx dev      builds the plugin on each save, and runs it in a WordPress site (needs Docker)",
					"  wphx build    writes the plugin and its ZIP, " + zip,
					"",
					"The plugin" + start
				];
			case Theme: ["  wphx build    writes the theme and its ZIP, " + zip, "", "The theme" + start];
		};
	}
}
