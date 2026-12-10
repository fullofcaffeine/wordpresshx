package wordpresshx.cli.project;

typedef ProjectBuildResult = {
	final manifestDigest:String;
	final outcome:String;

	/** Whether what WordPress loads changed, so that `wphx dev` asks its services to reload. */
	final reload:Bool;

	/** The PHP quality gate a `wphx dev` build left to run after publication, or null. */
	final deferredQuality:Null<DeferredPhpQuality>;

	/** `PluginPhpQuality.stageIdentity` of the live plugin's PHP after this build, or null for a project without a plugin. */
	final phpStage:Null<String>;

	/**
		Whether a later `wphx dev` save that changes only the text of line
		comments may stand for this build (CommentBlindInputs): it ran no
		editor (Genes) and no markup (reflaxe.php) compile, the compiles that
		read more of the source than its tokens.
	**/
	final commentBlind:Bool;
}
