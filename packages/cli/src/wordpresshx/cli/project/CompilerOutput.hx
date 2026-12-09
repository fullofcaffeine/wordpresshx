package wordpresshx.cli.project;

import haxe.Exception;
import js.lib.Error;
import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.HaxeReport;
import wordpresshx.cli.SourcePosition.SourceOrigin;
import wordpresshx.cli.closedjson.JsonParser;
import wordpresshx.cli.closedjson.JsonReader;

/** A directory whose files machine output names below a token, such as `<editor-build>`. **/
typedef NamedRoot = {
	final path:String;
	final token:String;
	final origin:SourceOrigin;
}

/**
	The errors of a failed Haxe compile of a project (HaxeReport), with each
	reported file located.

	A project file gets its project-relative path, with `origin: generated`
	below the state root. Every other file keeps its absolute path for the
	terminal only; machine output names it below a named root (ADR-016):

	- a root that the compile passes, such as its temporary stage
	  (`<editor-build>`, `<markup-build>`, `<wphx-api>`) or the SDK checkout
	  (`<browser-sdk>`, `<reflaxe>`);
	- `<haxe-std>`, Haxe's standard library: the `std` directory that holds
	  `StdTypes.hx`;
	- `<haxelib:NAME>`, a Haxe library: the directory that holds its
	  `haxelib.json`, whose `name` gives NAME;
	- `<external>`, any other file, by its name alone.
**/
class CompilerOutput {
	static final LIBRARY_NAME = ~/^[A-Za-z0-9_.-]+$/;

	/**
		The errors in `stderr`, what a compile run in `cwd` printed there.
		Haxe prints a file as its class path gave it, so a relative file is
		resolved against `cwd` when it exists there and against the project
		root otherwise (where wphx's own hints point). Only stderr is read:
		Haxe prints `trace`, `Sys.println` and macro `Context.info` lines on
		stdout, and none of them is an error.
	**/
	public static function errors(context:ProjectContext, stderr:String, cwd:String, roots:Array<NamedRoot>):Array<HaxeError> {
		final root = real(context.bootstrap.root);
		final named = [
			for (item in roots)
				{path: real(item.path), token: item.token, origin: item.origin}
		];
		final stateRoot = context.bootstrap.stateRoot;
		return HaxeReport.read(stderr, file -> locate(file, cwd, root, stateRoot, named));
	}

	public static function root(path:String, token:String, origin:SourceOrigin):NamedRoot {
		return {path: path, token: token, origin: origin};
	}

	static function locate(file:String, cwd:String, root:String, stateRoot:String, roots:Array<NamedRoot>):HaxeLocation {
		final resolved = real(Path.isAbsolute(file) ? file : relative(file, cwd, root));
		final inProject = below(resolved, root);
		if (inProject != null) {
			final generated = inProject == stateRoot || StringTools.startsWith(inProject, stateRoot + "/");
			return {path: inProject, display: inProject, origin: generated ? SourceOrigin.Generated : SourceOrigin.Project};
		}
		for (item in roots) {
			final rest = below(resolved, item.path);
			if (rest != null) {
				return {path: item.token + "/" + rest, display: resolved, origin: item.origin};
			}
		}
		var directory = Path.dirname(resolved);
		while (true) {
			if (Path.basename(directory) == "std" && Fs.existsSync(Path.join(directory, "StdTypes.hx"))) {
				return {path: "<haxe-std>/" + below(resolved, directory), display: resolved, origin: SourceOrigin.External};
			}
			final name = libraryName(directory);
			if (name != null) {
				return {path: "<haxelib:" + name + ">/" + below(resolved, directory), display: resolved, origin: SourceOrigin.External};
			}
			final parent = Path.dirname(directory);
			if (parent == directory) {
				break;
			}
			directory = parent;
		}
		return {path: "<external>/" + Path.basename(resolved), display: resolved, origin: SourceOrigin.External};
	}

	/** `path` relative to `directory`, with `/` separators, or null when it is not below it. */
	static function below(path:String, directory:String):Null<String> {
		return StringTools.startsWith(path, directory + Path.sep) ? path.substr(directory.length + 1).split(Path.sep).join("/") : null;
	}

	/** The `name` in `directory`'s haxelib.json, or null when it has none or an unusable one. */
	static function libraryName(directory:String):Null<String> {
		final manifest = Path.join(directory, "haxelib.json");
		if (!Fs.existsSync(manifest)) {
			return null;
		}
		try {
			final name = JsonReader.from(JsonParser.parse(Fs.readFileSync(manifest).toString("utf8")), "haxelib.json", "WPHX2002").string("name", "WPHX2002");
			return LIBRARY_NAME.match(name) ? name : null;
		} catch (_:CliFailure) {
			return null;
		} catch (_:Exception) {
			return null;
		}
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
