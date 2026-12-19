package wordpresshx.cli.project;

import js.node.Buffer;

typedef PreparedArtifact = {
	final path:String;
	final rootId:String;
	final bytes:Buffer;
	final kind:String;
	final projectionIds:Array<String>;
	final validatorIds:Array<String>;

	/**
		For a copy of an author's file, such as a theme's external template,
		that file's path from the project root: the manifest names it as the
		copy's source, and the author's file itself is never an artifact.
	**/
	@:optional final authorSource:String;
}
