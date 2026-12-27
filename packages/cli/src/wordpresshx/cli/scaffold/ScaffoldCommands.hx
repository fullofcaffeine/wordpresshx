package wordpresshx.cli.scaffold;

import wordpresshx.cli.CliFailure;
import wordpresshx.cli.project.IdeConfiguration;
import wordpresshx.cli.project.ProjectLoader;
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
			IdeConfiguration.write(ProjectLoader.resolve(ProjectLoader.discover(plan.targetRoot)));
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
		final output = NodeGlobals.process().stdout;
		output.write("wphx " + plan.operation() + " " + plan.projectId + " [" + plan.profile + "]\n");
		for (file in plan.files) {
			output.write("  " + file.actionLabel() + " " + file.ownership.label() + " mode=" + file.mode + " sha256=" + file.sha256() + " bytes="
				+ file.sizeBytes() + " " + file.relativePath + "\n");
		}
		for (limitation in plan.limitations()) {
			output.write("  limitation " + limitation + "\n");
		}
		output.write(dryRun ? "planned only; no files written\n" : "published complete scaffold\n");
	}
}
