package wordpresshx.cli.project;

import haxe.Exception;
import js.lib.Error;
import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.HaxeReport;
import wordpresshx.cli.SourcePosition.SourceOrigin;

/**
	The errors of a failed Haxe compile of a project, with each position's
	file shown as a project-relative path, or as the absolute path of a build
	stage or a library outside the project (HaxeReport).
**/
class CompilerOutput {
	/**
		The errors in `output`, what a compile run in `cwd` printed. Haxe
		prints a file as its class path gave it, so a relative file is
		resolved against `cwd` when it exists there and against the project
		root otherwise (where wphx's own hints point). Files below
		`stageRoots`, the temporary roots that wphx wrote for the compile, and
		below the project's state root are generated.
	**/
	public static function errors(context:ProjectContext, output:String, cwd:String, stageRoots:Array<String>):Array<HaxeError> {
		final root = real(context.bootstrap.root);
		final stages = [for (stage in stageRoots) real(stage)];
		final stateRoot = context.bootstrap.stateRoot;
		return HaxeReport.read(output, file -> locate(file, cwd, root, stateRoot, stages));
	}

	static function locate(file:String, cwd:String, root:String, stateRoot:String, stages:Array<String>):HaxeLocation {
		final resolved = real(Path.isAbsolute(file) ? file : relative(file, cwd, root));
		if (StringTools.startsWith(resolved, root + Path.sep)) {
			final path = resolved.substr(root.length + 1).split(Path.sep).join("/");
			final generated = path == stateRoot || StringTools.startsWith(path, stateRoot + "/");
			return {path: path, origin: generated ? SourceOrigin.Generated : SourceOrigin.Project};
		}
		for (stage in stages) {
			if (StringTools.startsWith(resolved, stage + Path.sep)) {
				return {path: resolved, origin: SourceOrigin.Generated};
			}
		}
		return {path: resolved, origin: SourceOrigin.External};
	}

	static function relative(file:String, cwd:String, root:String):String {
		final inWorkingDirectory = Path.resolve(cwd, file);
		if (Fs.existsSync(inWorkingDirectory)) {
			return inWorkingDirectory;
		}
		final inProject = Path.resolve(root, file);
		return Fs.existsSync(inProject) ? inProject : inWorkingDirectory;
	}

	/** The real path, so that a symlinked temporary directory (macOS /var) still matches; the path as it is when it does not exist. */
	static function real(path:String):String {
		try {
			return Fs.realpathSync(path);
		} catch (_:Exception) {
			return Path.resolve(path);
		} catch (_:Error) {
			return Path.resolve(path);
		}
	}
}
