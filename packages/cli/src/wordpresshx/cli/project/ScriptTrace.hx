package wordpresshx.cli.project;

import haxe.Exception;
import js.node.Buffer;
import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.CommandHelp;
import wordpresshx.cli.NodeGlobals;
import wordpresshx.cli.SourceMapData;
import wordpresshx.cli.closedjson.JsonParser;
import wordpresshx.cli.closedjson.JsonReader;

/** One script or PHP file of the plugin, as its published source map describes it (EditorSourceMap, PhpOrigins). */
private typedef TracedScript = {
	final plugin:String;

	/** The file's path in the plugin, such as `editor/editor.js`. */
	final script:String;

	/** The version in the script's address; empty for PHP, whose errors name none. */
	final version:String;

	/** Whether `plugin` is the name of a theme; false for a script, whose address has the version. */
	final theme:Bool;

	final map:SourceMapData;
}

/** What the command writes under a line of the error. */
private typedef HaxePlace = {
	final text:String;

	/** The place in the project's code, or null for another place. */
	final own:Null<String>;

	/** The project's file of `own`. */
	final path:Null<String>;
}

/**
	`wphx trace <file or ->`: the Haxe lines of an error in the browser, or
	of a PHP error as WordPress logs it.

	An error in the editor or on a page names a place in the plugin's
	minified script, and an error in PHP a line of generated PHP. This
	command prints the stack as it is, and under each line that is in a file
	of this plugin the place in Haxe that it comes from, which it reads in
	the source maps of the last build.

	A script's address ends with the version of its bytes (`?ver=...`), so
	the command knows when the site runs another build than the maps are of.
	It then says so and fails, because the line would be a wrong one. A PHP
	error names no version, so there it can only say that it does not know.
**/
class ScriptTrace {
	static inline final STAGE = "trace";
	static inline final ARROW = "=> ";
	static inline final CHUNK = 65536;

	/** A place in a script, as Chrome, Firefox and Safari write it: the address, the line and the column, which both count from 1. The address has a limit, so that a log with a very long word takes no minutes. */
	static final PLACE = ~/(https?:\/\/[^\s()"'<>]{1,4096}?):([0-9]+):([0-9]+)(?![0-9:\/])/;

	static final VERSION = ~/[?&]ver=([^&#]*)/;

	/**
		A line of a PHP file, as PHP writes it: `Kitchen.php:12` and `Kitchen.php on line 12` in a message, also with the tags of
		`html_errors` and Xdebug, `Kitchen.php(12)` in a stack trace, and `line 12 of the file Kitchen.php` in WordPress's email.
		A path can have a space, but none after the plugin's folder. It starts where a word starts: a search from each character of
		a word would take minutes for a log with a very long one.
	**/
	static final PHP_PLACE = ~/(?:^|[\s'"()<>:])([^\s'"()<>:]+\.php)(?:<\/?\w+>)?(?::|\(| on line )(?:<\/?\w+>)?([0-9]+)|\bline ([0-9]+) of the file ((?:[A-Za-z]:)?[^'"()<>:]+?\.php)/;

	/** The folder of the plugin in the site of `wphx dev`, where PHP does not name the plugin (PluginGenerations). */
	static final DEVELOPMENT_COPY = ~/\/wordpresshx\/plugin\/g-[0-9a-f]+\/(.+)$/;

	/** A class that Haxe compiled, in the plugin's private runtime. The folder has a digest of the plugin's name. */
	static final HAXE_CLASS = ~/(?:^|\/)private\/wordpresshx\/runtime\/wphx_internal\/p[0-9a-f]+\/(.+)\.php$/;

	/** Whether the arguments ask for this command, and not for `wphx trace php` or `browser`, which read an index. */
	public static function accepts(arguments:Array<String>):Bool {
		return arguments[0] == "trace" && (arguments.length < 2 || (arguments[1] != "php" && arguments[1] != "browser"));
	}

	/** Print the stack with its Haxe places; the site runs another build than the maps are of: WPHX1301. */
	public static function run(arguments:Array<String>):Void {
		var stackPath:Null<String> = null;
		var projectPath:Null<String> = null;
		var mapsPath:Null<String> = null;
		var index = 1;
		while (index < arguments.length) {
			final argument = arguments[index++];
			switch argument {
				case "--project" if (projectPath == null && index < arguments.length):
					projectPath = arguments[index++];
				case "--maps" if (mapsPath == null && index < arguments.length):
					mapsPath = arguments[index++];
				case _ if (stackPath == null && (argument == "-" || !StringTools.startsWith(argument, "-"))):
					stackPath = argument;
				case _:
					usage();
			}
		}
		final stack = read(stackPath ?? usage());
		final project = projectOf(projectPath, mapsPath != null);
		final folder = mapsPath != null ? Path.resolve(mapsPath) : project == null ? usage() : Path.join(project.root, project.distributionRoot);
		final traced = scripts(folder, mapsPath != null);
		// A folder of maps may be of a released build, whose sources are not the ones of the last build here.
		final changed = project == null || mapsPath != null ? _ -> false : changedSince(project, traced[0].plugin);
		final result = explain(stack, traced, changed);
		NodeGlobals.process().stdout.write(result.text);
		if (result.other != null) {
			throw new CliFailure("WPHX1301", result.other, 3, STAGE, null, [
				"Build the source that the site runs, or pass the source maps of its build: wphx trace <file> --maps <folder>. " +
				"wphx build writes them beside the ZIP, in <plugin>-source-maps."
			]);
		}
	}

	static function usage<T>():T {
		throw new CliFailure("WPHX0001", "trace needs one file with the error's stack, or - to read it from standard input", 2, "command", null,
			CommandHelp.fix("trace"));
	}

	/** The project of the maps; `--maps` also works outside one. */
	static function projectOf(path:Null<String>, optional:Bool):Null<ProjectBootstrap> {
		try {
			return ProjectLoader.discover(path ?? NodeGlobals.process().cwd());
		} catch (failure:CliFailure) {
			if (optional && path == null) {
				return null;
			}
			throw failure;
		}
	}

	static function read(path:String):String {
		final text = path == "-" ? standardInput() : try Fs.readFileSync(path, "utf8") catch (_:Exception) {
			throw new CliFailure("WPHX1302", "the file with the stack cannot be read: " + path, 2, STAGE);
		};
		if (StringTools.trim(text) == "") {
			throw new CliFailure("WPHX1302", "the stack is empty", 2, STAGE, null, [
				"Copy the complete error from the browser's console, with the lines that start with `at`, or from WordPress's debug.log, with the lines that start with `#`."
			]);
		}
		return text;
	}

	static function standardInput():String {
		final parts:Array<Buffer> = [];
		while (true) {
			final part = Buffer.alloc(CHUNK);
			final size = try Fs.readSync(0, part, 0, CHUNK, null) catch (failure:Exception) {
				// On Windows, the end of a pipe is an error.
				if (failure.message.indexOf("EOF") < 0) {
					throw new CliFailure("WPHX1302", "the standard input cannot be read", 2, STAGE, null,
						["Save the error in a file, and run wphx trace <file>."]);
				}
				0;
			};
			if (size == 0) {
				return Buffer.concat(parts).toString("utf8");
			}
			parts.push(part.slice(0, size));
		}
	}

	/**
		The files whose maps are in `folder`: the maps of one build, or, for a distribution root, those that the last build wrote
		there. Beside them can be a folder with the maps of a release, under a name of its own.
	**/
	static function scripts(folder:String, exact:Bool):Array<TracedScript> {
		final found:Array<TracedScript> = [];
		try {
			for (name in (exact ? [""] : Fs.readdirSync(folder))) {
				if (exact || EditorSourceMap.isFolder(name)) {
					final maps:Array<TracedScript> = [];
					addScripts(Path.join(folder, name), maps);
					for (map in maps) {
						if (exact || name == EditorSourceMap.folder(map.plugin)) {
							found.push(map);
						}
					}
				}
			}
		} catch (failure:CliFailure) {
			throw failure;
		} catch (_:Exception) {
			// No such folder: nothing was built yet.
		}
		if (found.length == 0) {
			throw new CliFailure("WPHX1300", "there are no source maps to read the Haxe lines from", 3, STAGE, null, [
				exact ? "Pass the folder <plugin>-source-maps of a build." : "Run wphx build. A plugin without Haxe functions, blocks and editor entries has no source maps."
			]);
		}
		return found;
	}

	static function addScripts(folder:String, found:Array<TracedScript>):Void {
		for (name in Fs.readdirSync(folder)) {
			final path = Path.join(folder, name);
			if (Fs.statSync(path).isDirectory()) {
				addScripts(path, found);
			} else if (StringTools.endsWith(name, ".js.map") || StringTools.endsWith(name, ".php.map")) {
				found.push(script(path));
			}
		}
	}

	static function script(path:String):TracedScript {
		final code = "WPHX1303";
		try {
			final json = JsonReader.from(JsonParser.parse(Fs.readFileSync(path, "utf8")), "the source map", code);
			final about = json.object(EditorSourceMap.FIELD, code);
			return {
				plugin: about.string("plugin", code),
				script: about.string("script", code),
				version: about.has("version") ? about.string("version", code) : "",
				theme: about.has("theme") && about.boolean("theme", code),
				map: SourceMapData.read(json, code)
			};
		} catch (_:Exception) {
			throw new CliFailure(code, "this file is not a source map that wphx wrote: " + path, 3, STAGE, null,
				["Run wphx build again, which writes the source maps new."]);
		}
	}

	/**
		`stack` with the Haxe places under its lines, and what follows from
		them; `other` tells that the site runs another build. `changed` tells
		whether a project file is another one than the build read.
	**/
	static function explain(stack:String, scripts:Array<TracedScript>, changed:String->Bool):{text:String, other:Null<String>} {
		final out:Array<String> = [];
		final notes:Array<String> = [];
		final note = (text:String) -> if (notes.indexOf(text) < 0) notes.push(text);
		var first:Null<String> = null;
		var other:Null<String> = null;
		var own = false;
		var named = false;
		var renamed:Null<String> = null;
		final show = (arrow:String, place:HaxePlace) -> {
			out.push(arrow + place.text);
			first = first ?? place.own;
			final path = place.path;
			if (path != null && changed(path)) {
				note(path + " has changed since the last build, so this can be another line now. Run wphx build, and repeat the error with the new build.");
			}
		};
		for (line in ~/\r?\n/g.split(StringTools.rtrim(stack))) {
			out.push(line);
			final indent = ~/^\s*/;
			indent.match(line);
			if (!PLACE.match(line)) {
				var rest = line;
				while (PHP_PLACE.match(rest)) {
					named = true;
					final path = (PHP_PLACE.matched(1) ?? PHP_PLACE.matched(4)).split("\\").join("/");
					final place = phpPlace(path, number(PHP_PLACE.matched(2) ?? PHP_PLACE.matched(3)) - 1, scripts);
					rest = PHP_PLACE.matchedRight();
					if (place == null) {
						renamed = renamed ?? otherFolder(path, scripts);
						continue;
					}
					own = true;
					show(indent.matched(0) + ARROW, place);
					if (place.path != null) {
						note("PHP names no version of a file, so wphx cannot tell whether the site runs the last build.");
					}
				}
				continue;
			}
			named = true;
			final address = PLACE.matched(1);
			final version = VERSION.match(address) ? VERSION.matched(1) : null;
			final script = scriptAt(address, version, scripts);
			if (script == null) {
				continue;
			}
			own = true;
			if (version != null && version != script.version) {
				out.push(indent.matched(0) + ARROW + "not known: the site runs another build of this script");
				other = "the site runs another build of " + script.script + " (version " + version + ") than the source maps are of (version "
					+ script.version + ")";
				continue;
			}
			if (version == null) {
				note("The address of " + script.script + " has no `ver=`, so wphx cannot tell whether the site runs this build.");
			}
			show(indent.matched(0) + ARROW, placeOf(script, number(PLACE.matched(2)) - 1, number(PLACE.matched(3)) - 1, null));
		}
		out.push("");
		if (first != null) {
			out.push("First place in your code: " + first);
		} else if (!own && renamed != null) {
			out.push("The folder "
				+ renamed
				+ " has a file with the path of one of "
				+ scripts[0].plugin + ". If it is " + scripts[0].plugin + " under another name, write " + scripts[0].plugin +
					" for the name of the folder in the error, and run the command again.");
		} else if (!own) {
			out.push("No line of this error comes from the Haxe of "
				+ scripts[0].plugin + (named ? "." : ": it names no place in a script and no line of a PHP file that wphx can read. "
					+ "Copy the complete error from the browser's console, or from WordPress's debug.log."));
		} else if (other == null) {
			out.push("wphx knows no line of your code for this error. It can be in code that your code or WordPress calls.");
		}
		return {text: out.concat(notes).join("\n") + "\n", other: other};
	}

	/** The Haxe place of a line of a PHP file, or null for a file that wphx did not write or that names its author's own PHP. */
	static function phpPlace(path:String, line:Int, scripts:Array<TracedScript>):Null<HaxePlace> {
		final copy = DEVELOPMENT_COPY.match(path) ? DEVELOPMENT_COPY.matched(1) : null;
		final haxeClass = HAXE_CLASS.match(path) ? HAXE_CLASS.matched(1).split("/").join(".") : null;
		// The markup packages of two projects can have the same names, so the folder must be the plugin's. A class of the
		// private runtime has the plugin's digest in its path, so it is the plugin's in any folder.
		final script = Lambda.find(scripts,
			script -> copy == script.script
				|| StringTools.endsWith(path, folderOf(script, path) + script.script)
				|| (haxeClass != null && StringTools.endsWith(path, "/" + script.script)));
		if (script != null) {
			return placeOf(script, line, null, haxeClass);
		}
		final written = Lambda.exists(["includes/", "private/wordpresshx/"],
			folder -> (copy != null && StringTools.startsWith(copy, folder))
				|| Lambda.exists(scripts, script -> path.indexOf(folderOf(script, path) + folder) >= 0));
		return written ? {text: haxeClass == null ? "PHP that wphx adds" : unknownLine(haxeClass), own: null, path: null} : null;
	}

	/** The folder of the plugin or theme in `path`. A plugin and a theme can have the same name, so one in the other's place is not it. */
	static function folderOf(script:TracedScript, path:String):String {
		final name = "/" + script.plugin + "/";
		return path.indexOf((script.theme ? "/plugins" : "/themes") + name) >= 0 ? (script.theme ? "/themes" : "/plugins") + name : name;
	}

	/** The name of the folder that has a file with the path of one of ours, when it is not the plugin's name. */
	static function otherFolder(path:String, scripts:Array<TracedScript>):Null<String> {
		final script = Lambda.find(scripts, script -> StringTools.endsWith(path, "/" + script.script));
		if (script == null) {
			return null;
		}
		final folder = path.substr(0, path.length - script.script.length - 1);
		final name = folder.substr(folder.lastIndexOf("/") + 1);
		return name == script.plugin ? null : name;
	}

	static function unknownLine(haxeClass:Null<String>):String {
		return haxeClass == null ? "no source line is known for this place" : "the Haxe class " + haxeClass + ", which has no known line for this place";
	}

	/** The Haxe place of a line of a generated file. PHP names no column; `haxeClass` is the class of a file of the private runtime. */
	static function placeOf(script:TracedScript, line:Int, column:Null<Int>, haxeClass:Null<String>):HaxePlace {
		final origin = script.map.find(line, column ?? 0);
		if (origin == null) {
			return {text: unknownLine(haxeClass), own: null, path: null};
		}
		final source = script.map.sources[origin.source];
		final position = ":" + (origin.line + 1) + (column == null ? "" : ":" + (origin.column + 1));
		final project = EditorSourceMap.SCHEME + script.plugin + "/";
		if (StringTools.startsWith(source, project)) {
			final path = source.substr(project.length);
			return {text: path + position, own: path + position, path: path};
		}
		if (StringTools.startsWith(source, EditorSourceMap.PACKAGES)) {
			return {text: source.substr(EditorSourceMap.PACKAGES.length) + position + " (npm package)", own: null, path: null};
		}
		return {text: source.substr(EditorSourceMap.SDK.length)
			+ position
			+ (column == null ? " (WordPressHx or Haxe)" : " (WordPressHx, Genes or Haxe)")
			+ (haxeClass == null ? "" : ", in the Haxe class " + haxeClass),
			own: null,
			path: null
		};
	}

	/**
		The script that an address is of: its path ends with the script's path
		in the plugin, after the plugin's folder, or after another folder when
		the version is the script's, because a site can rename the folder.
	**/
	static function scriptAt(address:String, version:Null<String>, scripts:Array<TracedScript>):Null<TracedScript> {
		final path = ~/[?#]/.split(address)[0];
		return Lambda.find(scripts,
			script -> StringTools.endsWith(path, "/" + script.plugin + "/" + script.script)
				|| (script.version == version && StringTools.endsWith(path, "/" + script.script)));
	}

	/** Whether a project file is another one than the last build recorded in its effective inputs. */
	static function changedSince(project:ProjectBootstrap, plugin:String):String->Bool {
		final built:Map<String, String> = [];
		try {
			final record = Path.join(project.root, OwnershipPaths.plugin(project, plugin).metadataPath);
			final inputs = ProjectJson.parseStrict(Fs.readFileSync(record), "effective inputs");
			for (file in ProjectContract.array(inputs, "files", "effective inputs")) {
				built.set(ProjectContract.string(file, "path", "effective input"), ProjectContract.string(file, "sha256", "effective input"));
			}
		} catch (_:Exception) {
			// Without the record there is nothing to compare with.
			return _ -> false;
		}
		return path -> {
			final digest = built.get(path);
			digest != null
			&& digest != (try ProjectJson.digest(Fs.readFileSync(Path.join(project.root, path))) catch (_:Exception) null);
		};
	}

	static function number(digits:String):Int {
		return Std.parseInt(digits) ?? 0;
	}
}
