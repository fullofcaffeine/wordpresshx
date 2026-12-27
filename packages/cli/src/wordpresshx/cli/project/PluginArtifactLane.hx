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

	/** The licenses of the projects whose code is in the plugin or theme (LicenseNotices). */
	final Notices = "license-notices";

	/** An author's WordPress.org readme, copied verbatim from an asset root. */
	final PluginReadme = "plugin-readme";

	/** A theme file that WordPress loads from the theme folder: `style.css`, a template, `functions.php`, or the template reader. */
	final ThemeNative = "theme-native";

	/** A class of a theme's markup package, compiled by reflaxe.php with server HXX. */
	final ThemeMarkup = "theme-markup";

	/** A theme's stylesheet, copied from an asset root. */
	final ThemeAsset = "theme-asset";

	/**
		A theme template that the author keeps in hand-written PHP
		(`Templates.external`), copied as it is from an asset root. The file in
		the asset root is the author's, and wphx never writes it; the copy is
		owned like every other file of the theme.
	**/
	final ThemeExternal = "theme-external";

	public inline function label():String {
		return this;
	}

	/**
		Whether the full PHP quality gate (formatter, WPCS, PHP compatibility,
		PHPStan, symbols and autoload) checks the file: every PHP file that wphx
		generates. Assets are not PHP, and a hand-written template is the
		author's code, which wphx checks only with `php -l`.
	**/
	public function inQualityGate():Bool {
		return switch (abstract) {
			case BlockAsset | Notices | PluginReadme | ThemeAsset | ThemeExternal: false;
			case _: true;
		};
	}
}
