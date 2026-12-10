package wordpresshx.cli.project;

import wordpresshx.cli.CliFailure;

/**
	The project's typing compile failed on the compile server (the first
	request of a `wphx dev` build). It is reported like any failure; `wphx dev`
	then checks it with a direct compile of the same source, off the build's
	path (DirectTypingCheck), because a server can return a wrong result.
**/
class ServerTypingFailure extends CliFailure {
	public function new(failure:CliFailure) {
		super(failure.code, failure.message, failure.exitCode, failure.stage, failure.relativePath, failure.remediations, failure, failure.compilerErrors,
			failure.paths);
	}
}
