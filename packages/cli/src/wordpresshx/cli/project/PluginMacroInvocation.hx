package wordpresshx.cli.project;

typedef PluginMacroInvocation = {
	final temporaryRoot:String;
	final sourceRoot:String;
	final planPath:String;
	final projectId:String;
	final profileId:String;
	final sourceRoots:Array<String>;

	/** The configured entry point class, which must declare the plugin (`WordPress.plugin`). */
	final entryPoint:String;
}
