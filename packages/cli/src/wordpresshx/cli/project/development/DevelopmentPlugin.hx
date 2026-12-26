package wordpresshx.cli.project.development;

import js.node.Buffer;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.project.EditorSourceMap;
import wordpresshx.cli.project.LicenseNotices;
import wordpresshx.cli.project.ProjectJson as OwnershipJson;
import wordpresshx.cli.project.PluginCompilationRegistry;
import wordpresshx.cli.project.PluginEmitter;
import wordpresshx.cli.project.ProjectContext;
import wordpresshx.cli.project.ProjectFiles;
import wordpresshx.plan.PluginPlan;

/** Validated current native plugin generation available to a development provider. */
class DevelopmentPlugin {
	public final slug:String;
	public final relativeDirectory:String;

	/** Where the build put the source maps of the plugin's scripts, relative to the project root; a plugin without scripts has no such folder. */
	public final sourceMapDirectory:String;

	public final entry:String;
	public final bootstrapClass:String;

	public static function from(context:ProjectContext, plan:PluginPlan):DevelopmentPlugin {
		var wordpressRoot:Null<String> = null;
		for (root in context.bootstrap.outputRoots) {
			if (root.id == "wordpress") {
				wordpressRoot = root.path;
			}
		}
		if (wordpressRoot == null) {
			return invalid("the typed plugin has no authenticated WordPress output root");
		}
		final relativeDirectory = wordpressRoot + "/" + plan.slug;
		ProjectFiles.requireDirectory(context.bootstrap.root, relativeDirectory, "generated development plugin", "service-start");
		// PHP and block.json are re-derived and compared byte for byte; the other files were validated when they were built.
		final blocks = PluginCompilationRegistry.blocks(context.bootstrap.root);
		final expected = new Map<String, Null<Buffer>>();
		for (file in PluginEmitter.emitPhp(context, plan, blocks).files) {
			expected.set(relativeDirectory + "/" + file.relativePath, file.bytes);
		}
		for (path in PluginEmitter.blockFiles(plan, blocks).concat([LicenseNotices.PATH])) {
			expected.set(relativeDirectory + "/" + path, null);
		}
		for (block in blocks) {
			expected.set(relativeDirectory + "/blocks/" + block.slug + "/block.json", Buffer.from(block.metadata, "utf8"));
		}
		final expectedFiles = [for (path in expected.keys()) path];
		expectedFiles.sort((left, right) -> left < right ? -1 : left > right ? 1 : 0);
		final actualFiles = ProjectFiles.discover(context.bootstrap.root, relativeDirectory, null, "generated development plugin");
		if (actualFiles.join("\n") != expectedFiles.join("\n")) {
			return invalid("the published plugin tree differs from the current typed emission");
		}
		for (path in expectedFiles) {
			final bytes = expected.get(path);
			if (bytes == null) {
				continue;
			}
			final actual = ProjectFiles.read(context.bootstrap.root, path, "generated development plugin file", "service-start");
			if (OwnershipJson.digest(actual) != OwnershipJson.digest(bytes)) {
				return invalid("the published plugin bytes differ from the current typed emission");
			}
		}
		return new DevelopmentPlugin(plan.slug, relativeDirectory, context.bootstrap.distributionRoot
			+ "/"
			+ EditorSourceMap.folder(plan.slug),
			plan.slug
			+ "/"
			+ plan.slug
			+ ".php", plan.php.namespace
			+ "\\Bootstrap");
	}

	function new(slug:String, relativeDirectory:String, sourceMapDirectory:String, entry:String, bootstrapClass:String) {
		this.slug = slug;
		this.relativeDirectory = relativeDirectory;
		this.sourceMapDirectory = sourceMapDirectory;
		this.entry = entry;
		this.bootstrapClass = bootstrapClass;
	}

	static function invalid<T>(message:String):T {
		throw new CliFailure("WPHX2332", "Could not derive a deployable development plugin: " + message, 7, "service-start", null, [
			"Run wphx build to restore the complete owned plugin generation, or use --services=none for compile/watch-only development."
		]);
	}
}
