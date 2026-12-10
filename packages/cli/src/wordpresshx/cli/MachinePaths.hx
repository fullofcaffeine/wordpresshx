package wordpresshx.cli;

import haxe.Exception;
import js.lib.Error;
import js.node.Fs;
import js.node.Os;
import js.node.Path;
import wordpresshx.cli.HaxeReport.HaxeLocation;
import wordpresshx.cli.SourcePosition.SourceOrigin;
import wordpresshx.cli.closedjson.JsonParser;
import wordpresshx.cli.closedjson.JsonReader;
import wordpresshx.cli.closedjson.JsonValue;

/** A directory whose files machine output names below a token, such as `<editor-build>`. **/
typedef NamedRoot = {
	final path:String;
	final token:String;
	final origin:SourceOrigin;
}

/**
	How machine output names a file of this machine: never by its absolute
	path (ADR-016). Only the terminal shows absolute paths, so that an editor
	can open them.

	- A project file has its project-relative path, with `origin: generated`
	  below the state root; the project root itself is `.`.
	- A file below a named root that a compile passes, such as its temporary
	  stage (`<editor-build>`, `<markup-build>`, `<wphx-api>`) or the SDK
	  checkout (`<browser-sdk>`, `<reflaxe>`), is below that token.
	- `<haxe-std>` is Haxe's standard library: the `std` directory that holds
	  `StdTypes.hx`.
	- `<haxelib:NAME>` is a Haxe library: the directory that holds its
	  `haxelib.json`, whose `name` gives NAME.
	- `<external>` and the file name name any other file.

	`locate` names a file that a compiler reported (a diagnostic's `source`);
	`text` names the same way each absolute path in a message, a note, a fix
	or a remediation (PathText), and `json` each string of an event. In a
	text, an absolute path is a file of this machine when it is below the
	project, a named root, the home folder (`~/` included) or the temporary
	folder, when it has two segments or more and exists, or when it has
	three segments or more and its parent directory exists. Every other
	absolute path, such as a REST route (`/wp-json/acme/v1`, `/users/me`),
	stays as it is.
**/
class MachinePaths implements PathNames {
	static final LIBRARY_NAME = ~/^[A-Za-z0-9_.-]+$/;

	/** The project root as given and as its real path, or nothing outside a project. */
	final projectRoots:Array<String>;

	/** The project-relative state root (`paths.stateRoot`), or null. */
	final stateRoot:Null<String>;

	/** Each named root as given and as its real path. */
	final roots:Array<NamedRoot>;

	/** Every directory a text's path may start with: the project, the named roots, the home folder and the temporary folder. */
	final known:Array<String>;

	/** The home folder, or null when the system gives none. */
	final home:Null<String>;

	public function new(projectRoot:Null<String>, stateRoot:Null<String>, roots:Array<NamedRoot>) {
		this.projectRoots = projectRoot == null ? [] : forms(projectRoot);
		this.stateRoot = stateRoot;
		this.roots = [
			for (root in roots)
				for (form in forms(root.path))
					{path: form, token: root.token, origin: root.origin}
		];
		this.home = homeFolder();
		final home = this.home;
		// A file system root, such as the home folder `/` of some containers, would make every absolute path known.
		this.known = projectRoots.concat([for (root in this.roots) root.path])
			.concat(home == null ? [] : forms(home))
			.concat(forms(Os.tmpdir()))
			.filter(directory -> Path.dirname(directory) != directory);
	}

	public static function root(path:String, token:String, origin:SourceOrigin):NamedRoot {
		return {path: path, token: token, origin: origin};
	}

	/**
		Where `file`, as a compile run in `cwd` printed it, is. Haxe prints a
		file as its class path gave it, so a relative file is resolved against
		`cwd` when it exists there and against the project root otherwise
		(where wphx's own hints point).
	**/
	public function locate(file:String, cwd:String):HaxeLocation {
		return name(real(Path.isAbsolute(file) ? file : relative(file, cwd)));
	}

	/** `value` with each absolute path of this machine in it named as `locate` names it (PathNames). */
	public function text(value:String):String {
		return PathText.rewrite(value, known, machineName);
	}

	/** The name of a path that PathText found, or null when it names no file of this machine. */
	function machineName(candidate:String):Null<String> {
		final home = this.home;
		final path = StringTools.startsWith(candidate, "~") ? (home == null ? null : home + candidate.substr(1)) : candidate;
		// A path of another platform's form, such as C:\ on POSIX, is not absolute here and names no file of this machine.
		if (path == null || !Path.isAbsolute(path)) {
			return null;
		}
		final resolved = Path.resolve(path);
		final file = Lambda.exists(known, directory -> within(resolved, directory) != null)
			|| (segments(resolved) >= 2 && Fs.existsSync(resolved))
			|| (segments(resolved) >= 3 && Fs.existsSync(Path.dirname(resolved)));
		return file ? name(real(resolved)).path : null;
	}

	public function json(value:JsonValue):JsonValue {
		return switch (value) {
			case StringValue(content): StringValue(text(content));
			case ArrayValue(values): ArrayValue([for (item in values) json(item)]);
			case ObjectValue(fields): ObjectValue([for (field in fields) {name: field.name, value: json(field.value)}]);
			case NullValue | BoolValue(_) | NumberValue(_): value;
		};
	}

	function name(resolved:String):HaxeLocation {
		for (root in projectRoots) {
			final inProject = within(resolved, root);
			if (inProject != null) {
				final state = stateRoot;
				final generated = state != null && (inProject == state || StringTools.startsWith(inProject, state + "/"));
				final path = inProject.length == 0 ? "." : inProject;
				return {path: path, display: path, origin: generated ? SourceOrigin.Generated : SourceOrigin.Project};
			}
		}
		for (root in roots) {
			final rest = within(resolved, root.path);
			if (rest != null) {
				return {path: rest.length == 0 ? root.token : root.token + "/" + rest, display: resolved, origin: root.origin};
			}
		}
		var directory = Path.dirname(resolved);
		while (true) {
			final rest = within(resolved, directory);
			if (rest != null && Path.basename(directory) == "std" && Fs.existsSync(Path.join(directory, "StdTypes.hx"))) {
				return {path: "<haxe-std>/" + rest, display: resolved, origin: SourceOrigin.External};
			}
			final library = libraryName(directory);
			if (rest != null && library != null) {
				return {path: "<haxelib:" + library + ">/" + rest, display: resolved, origin: SourceOrigin.External};
			}
			final parent = Path.dirname(directory);
			if (parent == directory) {
				break;
			}
			directory = parent;
		}
		return {path: "<external>/" + Path.basename(resolved), display: resolved, origin: SourceOrigin.External};
	}

	/** `path` relative to `directory`, with `/` separators: empty when it is the directory, null when it is not below it. */
	static function within(path:String, directory:String):Null<String> {
		if (path == directory) {
			return "";
		}
		final prefix = StringTools.endsWith(directory, Path.sep) ? directory : directory + Path.sep;
		return StringTools.startsWith(path, prefix) ? path.substr(prefix.length).split(Path.sep).join("/") : null;
	}

	static function segments(path:String):Int {
		return [for (segment in path.split(Path.sep)) if (segment.length > 0) segment].length;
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

	function relative(file:String, cwd:String):String {
		final inWorkingDirectory = Path.resolve(cwd, file);
		if (Fs.existsSync(inWorkingDirectory) || projectRoots.length == 0) {
			return inWorkingDirectory;
		}
		final inProject = Path.resolve(projectRoots[projectRoots.length - 1], file);
		return Fs.existsSync(inProject) ? inProject : inWorkingDirectory;
	}

	/** The home folder; null when the system gives none (Node throws when HOME is unset and the user has no passwd entry). */
	static function homeFolder():Null<String> {
		try {
			final home = Os.homedir();
			return home.length == 0 ? null : home;
		} catch (_:Exception) {
			return null;
		} catch (_:Error) {
			return null;
		}
	}

	/** `path` resolved, and also its real path when that differs (a symlinked temporary directory, as macOS /var is). */
	static function forms(path:String):Array<String> {
		final resolved = Path.resolve(path);
		final actual = real(resolved);
		return actual == resolved ? [resolved] : [resolved, actual];
	}

	/** The real path, so that a symlinked temporary directory still matches; the path as it is when it does not exist. */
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
