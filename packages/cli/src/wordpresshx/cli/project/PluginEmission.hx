package wordpresshx.cli.project;

import js.node.Buffer;
import wordpresshx.cli.project.PluginRestClient.PluginRestClientFile;
import wordpresshx.plan.PluginPlan;

using wordpresshx.cli.project.PluginPlanTools;

/** What a generated folder and its ZIP are: a plugin or a theme. */
enum abstract DeployableKind(String) to String {
	final Plugin = "plugin";
	final Theme = "theme";
}

/**
	Complete deterministic native emission of one deployable, a plugin or a
	theme, and its typed receipts. The publisher, the ZIP and the PHP
	quality gate read only what is here, so they take a theme's files as
	they take a plugin's.
**/
class PluginEmission {
	public final kind:DeployableKind;

	/** The folder name, ZIP name and text domain. */
	public final slug:String;

	public final profile:String;

	/** The project-relative path of the file that declares the deployable. */
	public final sourcePath:String;

	/** Whether the files include a plugin's private Haxe runtime (ADR-018); a theme has none. */
	public final hasPrivateRuntime:Bool;

	/** The capabilities besides WordPress's own that the generated PHP checks (`PluginPlanTools.customCapabilities`); a theme has none. */
	public final customCapabilities:Array<String>;

	/** The PHP of other plugins that the check of the generated PHP reads (`externPhp`); a theme has none. */
	public final externPhp:Array<ExternPhpFile>;

	public final files:Array<PluginEmittedFile>;

	/** The files of the npm package `<slug>-client`, published beside the ZIP and never in it; empty for a plugin without REST routes and for a theme. */
	public final client:Array<PluginRestClientFile>;

	/** The source maps of the scripts and of the PHP that comes from Haxe, by the file's path and `.map`, published beside the ZIP and never in it (EditorSourceMap, PhpOrigins). */
	public var sourceMaps(default, null):Array<PluginRestClientFile> = [];

	public final planBytes:Buffer;
	public final planSha256:String;
	public final resultBytes:Buffer;
	public final resultSha256:String;

	public function new(kind:DeployableKind, slug:String, profile:String, sourcePath:String, hasPrivateRuntime:Bool, customCapabilities:Array<String>,
			externPhp:Array<ExternPhpFile>, files:Array<PluginEmittedFile>, client:Array<PluginRestClientFile>, planBytes:Buffer, resultBytes:Buffer) {
		this.kind = kind;
		this.slug = slug;
		this.profile = profile;
		this.sourcePath = sourcePath;
		this.hasPrivateRuntime = hasPrivateRuntime;
		this.customCapabilities = customCapabilities;
		this.externPhp = externPhp;
		this.files = files.copy();
		this.files.sort((left, right) -> compareText(left.relativePath, right.relativePath));
		for (file in this.files) {
			final origins = file.origins;
			final map = origins == null ? null : PhpOrigins.encode(kind == Theme, slug, file.relativePath, origins);
			if (map != null) {
				sourceMaps.push({path: file.relativePath + ".map", bytes: Buffer.from(map, "utf8")});
			}
		}
		this.client = client.copy();
		this.planBytes = planBytes;
		this.planSha256 = wordpresshx.cli.ownership.OwnershipJson.digest(planBytes);
		this.resultBytes = resultBytes;
		this.resultSha256 = wordpresshx.cli.ownership.OwnershipJson.digest(resultBytes);
	}

	/** A plugin's emission. */
	public static function ofPlugin(plan:PluginPlan, externPhp:Array<ExternPhpFile>, files:Array<PluginEmittedFile>, planBytes:Buffer,
			resultBytes:Buffer):PluginEmission {
		return new PluginEmission(Plugin, plan.slug, plan.profile, plan.location.path, plan.hasPrivateRuntime(), plan.customCapabilities(), externPhp, files,
			PluginRestClient.files(plan), planBytes, resultBytes);
	}

	/** This emission, with the source maps of its scripts too. */
	public function withSourceMaps(maps:Array<PluginRestClientFile>):PluginEmission {
		sourceMaps = sourceMaps.concat(maps);
		return this;
	}

	static function compareText(left:String, right:String):Int {
		return left < right ? -1 : left > right ? 1 : 0;
	}
}
