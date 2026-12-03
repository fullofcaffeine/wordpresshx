package wordpresshx.cli.project;

/** Closed ownership classification for generated plugin files. */
enum abstract PluginArtifactLane(String) {
	final PublicNative = "public-native";

	/** A class of the markup package, compiled by reflaxe.php with server HXX (public PHP, ADR-005). */
	final PublicMarkup = "public-markup";

	final PrivateRuntime = "private-stock-haxe-runtime";
	final PrivateClassmap = "private-classmap";
	final PrivateManifest = "private-runtime-manifest";
	final BlockAsset = "block-asset";

	public inline function label():String {
		return this;
	}
}
