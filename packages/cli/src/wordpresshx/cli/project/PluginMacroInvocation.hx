package wordpresshx.cli.project;

typedef PluginMacroInvocation = {
	/** The private directory of this compile, which `PluginMacroRuntime.discard` removes; null for a compile through the server, whose session keeps its directory. */
	final temporaryRoot:Null<String>;

	final sourceRoot:String;
	final planPath:String;
	final projectId:String;
	final profileId:String;
	final sourceRoots:Array<String>;

	/** The test roots that the compile also types and that are not in `sourceRoots`; `WordPress.retypeProjectSources` types their modules again. */
	final testRoots:Array<String>;

	/** The project's asset roots, where a block's stylesheet must be (`WordPress.blockStylesheet`). */
	final assetRoots:Array<String>;

	/** The configured entry point class, which must declare the plugin (`WordPress.plugin`). */
	final entryPoint:String;
}
