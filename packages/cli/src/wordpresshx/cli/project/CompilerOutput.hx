package wordpresshx.cli.project;

import wordpresshx.cli.HaxeReport;
import wordpresshx.cli.MachinePaths;
import wordpresshx.cli.SourcePosition.SourceOrigin;

/**
	The errors of a failed Haxe compile of a project (HaxeReport), with each
	reported file located as machine output names it (MachinePaths): a
	project file by its project-relative path, any other file below a named
	root, never by its absolute path (ADR-016). The terminal still shows the
	absolute path of a file outside the project.

	A compile builds its `paths` once, with the roots it passes, such as its
	temporary stage (`<editor-build>`, `<markup-build>`, `<wphx-api>`) or the
	SDK checkout (`<browser-sdk>`, `<reflaxe>`), and gives them to its
	`CliFailure` too, so that the failure's message, notes and fixes name a
	file as its `source` does.
**/
class CompilerOutput {
	public static function paths(context:ProjectContext, roots:Array<NamedRoot>):MachinePaths {
		return new MachinePaths(context.bootstrap.root, context.bootstrap.stateRoot, roots);
	}

	/**
		The errors in `stderr`, what a compile run in `cwd` printed there. Only
		stderr is read: Haxe prints `trace`, `Sys.println` and macro
		`Context.info` lines on stdout, and none of them is an error.
	**/
	public static function errors(paths:MachinePaths, stderr:String, cwd:String):Array<HaxeError> {
		return HaxeReport.read(stderr, file -> paths.locate(file, cwd));
	}

	/**
		A compile's transcript, for the failure's message: the project's
		files relative to the project root, as the error lines show them, and
		every other file by its absolute path, which the terminal shows so
		that an editor can open it. Machine output names those files with the
		failure's `paths` (CliEventStream).
	**/
	public static function transcript(context:ProjectContext, text:String):String {
		return StringTools.replace(text, context.bootstrap.root + "/", "");
	}

	public static function root(path:String, token:String, origin:SourceOrigin):NamedRoot {
		return MachinePaths.root(path, token, origin);
	}
}
