package wordpresshx.cli.project;

/** Closed ownership classification for generated plugin and theme files. */
enum abstract PluginArtifactLane(String) {
	final PublicNative = "public-native";

	/** A class of the markup package, compiled by reflaxe.php with server HXX (public PHP, ADR-005). */
	final PublicMarkup = "public-markup";

	final PrivateRuntime = "private-stock-haxe-runtime";
	final PrivateClassmap = "private-classmap";
	final PrivateManifest = "private-runtime-manifest";
	final BlockAsset = "block-asset";

	/** A theme file that WordPress loads from the theme folder: `style.css`, a template, `functions.php`, or the template reader. */
	final ThemeNative = "theme-native";

	/** A class of a theme's markup package, compiled by reflaxe.php with server HXX. */
	final ThemeMarkup = "theme-markup";

	/** A theme's stylesheet, copied from an asset root. */
	final ThemeAsset = "theme-asset";

	public inline function label():String {
		return this;
	}

	/** Whether the file is an asset that the PHP quality gate leaves out of its stage. */
	public function isAsset():Bool {
		return switch (abstract) {
			case BlockAsset | ThemeAsset: true;
			case _: false;
		};
	}
}
