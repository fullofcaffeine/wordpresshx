package wordpresshx.cli.project;

import haxe.Resource;
import js.node.Buffer;
import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.CliFailure;

/**
	The guide for coding agents that a plugin's AGENTS.md points to: one page
	for each kind of code, from `packages/cli/assets/agent-guide-plugin/`,
	which wphx.hxml embeds. AGENTS.md belongs to the project's author and holds
	only what every task needs; an agent reads a page when it needs one. The
	pages belong to wphx, so they always describe the installed version.
	`packages/cli/scripts/test-agent-instructions.py` compiles every example.
**/
class AgentGuide {
	/** Below the project root. A project does not say whether it is a plugin before its first compile, so a theme has the pages too. */
	public static inline final DIRECTORY = IdeConfiguration.DIRECTORY + "/guide/plugin";

	static inline final RESOURCE_PREFIX = "wordpresshx-agent-guide/plugin/";

	/** Write the pages for `context`'s project below its root, where `DIRECTORY` exists, and remove a page that this wphx does not have. */
	public static function write(context:ProjectContext):Void {
		final directory = Path.join(context.bootstrap.root, DIRECTORY);
		final entryPoint = PluginMacroRuntime.entryPoint(context).split(".");
		final packageName = entryPoint.slice(0, entryPoint.length - 1).join(".");
		final projectId = PluginPlanReader.configuredProjectId(context);
		final pages = [
			for (name in Resource.listNames())
				if (StringTools.startsWith(name, RESOURCE_PREFIX)) name.substr(RESOURCE_PREFIX.length)
		];
		for (page in pages) {
			CompileServerSession.writeIfChanged(Path.join(directory, page), Buffer.from(text(RESOURCE_PREFIX + page, projectId, packageName), "utf8"));
		}
		for (name in Fs.readdirSync(directory)) {
			if (pages.indexOf(name) < 0) {
				Fs.unlinkSync(Path.join(directory, name));
			}
		}
	}

	/** The embedded text `resource`, with the project's slug and package in its examples. */
	public static function text(resource:String, projectId:String, packageName:String):String {
		final source = Resource.getString(resource);
		if (source == null) {
			throw new CliFailure("WPHX3300", "this wphx build lacks the instructions for coding agents", 70, "scaffold-plan");
		}
		return source.split("{{SLUG}}")
			.join(projectId)
			.split("{{OPTION_PREFIX}}")
			.join(projectId.split("-").join("_") + "_")
			.split("{{PACKAGE}}")
			.join(packageName)
			.split("{{PATH}}")
			.join(packageName.split(".").join("/"));
	}
}
