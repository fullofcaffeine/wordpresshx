package wordpresshx.cli.project;

import js.node.Buffer;
import wordpresshx.cli.project.PhpOrigins.PhpOrigin;

/** One file of the generated plugin: native PHP, private runtime, or block asset. */
class PluginEmittedFile {
	public final lane:PluginArtifactLane;
	public final role:String;
	public final relativePath:String;
	public final bytes:Buffer;
	public final sha256:String;

	/**
		For a copy of an author's file (plugin readme or external template), that file's path from
		the project root, which the ownership manifest names as the copy's
		source; null for a file that wphx generates.
	**/
	public final authorSource:Null<String>;

	/** The Haxe line of each line, for PHP that a compiler made from Haxe (PhpOrigins); null for every other file. */
	public final origins:Null<Array<Null<PhpOrigin>>>;

	public function new(lane:PluginArtifactLane, role:String, relativePath:String, source:String, ?authorSource:String, ?origins:Array<Null<PhpOrigin>>) {
		this.lane = lane;
		this.role = role;
		this.relativePath = relativePath;
		this.bytes = Buffer.from(source, "utf8");
		this.sha256 = wordpresshx.cli.Content.digest(source);
		this.authorSource = authorSource;
		this.origins = origins;
	}

	public function artifactKind():String {
		return switch lane {
			case PublicNative: "wordpress.plugin.public-php." + role;
			case PublicMarkup: "wordpress.plugin.public-markup.php";
			case PrivateRuntime: "wordpress.plugin.private-stock-haxe.php";
			case PrivateClassmap: "wordpress.plugin.private-classmap.php";
			case PrivateManifest: "wordpress.plugin.private-runtime-manifest.json";
			case BlockAsset: "wordpress.plugin.block-asset." + role;
			case Notices: "wordpress." + role;
			case PluginReadme: "wordpress.plugin.author-file-copy.readme";
			case ThemeNative: "wordpress.theme.native." + role;
			case ThemeMarkup: "wordpress.theme.public-markup.php";
			case ThemeAsset: "wordpress.theme.asset." + role;
			case ThemeExternal: "wordpress.theme.author-file-copy." + role;
		};
	}
}
