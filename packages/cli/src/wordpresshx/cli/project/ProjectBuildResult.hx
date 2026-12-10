package wordpresshx.cli.project;

typedef ProjectBuildResult = {
	final manifestDigest:String;
	final outcome:String;

	/** Whether what WordPress loads changed, so that `wphx dev` asks its services to reload. */
	final reload:Bool;
}
