package wordpresshx.cli.project;

import haxe.Exception;
import js.node.Buffer;
import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.CliFailure;
import wordpresshx.cli.NodeGlobals;
import wordpresshx.cli.SourceMapData;
import wordpresshx.cli.closedjson.JsonParser;
import wordpresshx.cli.closedjson.JsonReader;

/** One script of the plugin, as its published source map describes it (EditorSourceMap). */
private typedef TracedScript = {
	final plugin:String;

	/** The script's path in the plugin, such as `editor/editor.js`. */
	final script:String;

	final version:String;

	final map:SourceMapData;
}

/**
	`wphx trace <file or ->`: the Haxe lines of an error in the browser.

	An error in the editor or on a page names a place in the plugin's
	minified script. This command prints the stack as it is, and under each
	line that is in a script of this plugin the place in Haxe that it comes
	from, which it reads in the source maps of the last build.

	A script's address ends with the version of its bytes (`?ver=...`), so
	the command knows when the site runs another build than the maps are of.
	It then says so and fails, because the line would be a wrong one.
**/
class ScriptTrace {
	static inline final STAGE = "trace";
	static inline final ARROW = "=> ";
	static inline final CHUNK = 65536;

	/** A place in a script, as Chrome, Firefox and Safari write it: the address, the line and the column, which both count from 1. */
	static final PLACE = ~/(https?:\/\/[^\s()"'<>]+?):([0-9]+):([0-9]+)(?![0-9:\/])/;

	static final VERSION = ~/[?&]ver=([^&#]*)/;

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
			["Use: wphx trace <file or -> [--project <path>] [--maps <folder>]"]);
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
				"Copy the complete error from the browser's console, with the lines that start with `at`."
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

	/** The scripts whose maps are in `folder`: the maps of one build, or, for a distribution root, the folders with maps in it. */
	static function scripts(folder:String, exact:Bool):Array<TracedScript> {
		final found:Array<TracedScript> = [];
		try {
			for (name in (exact ? [""] : Fs.readdirSync(folder))) {
				if (exact || EditorSourceMap.isFolder(name)) {
					addScripts(Path.join(folder, name), found);
				}
			}
		} catch (failure:CliFailure) {
			throw failure;
		} catch (_:Exception) {
			// No such folder: nothing was built yet.
		}
		if (found.length == 0) {
			throw new CliFailure("WPHX1300", "there are no source maps to read the Haxe lines from", 3, STAGE, null, [
				exact ? "Pass the folder <plugin>-source-maps of a build." : "Run wphx build. A plugin without blocks and editor entries has no scripts, and so no source maps."
			]);
		}
		return found;
	}

	static function addScripts(folder:String, found:Array<TracedScript>):Void {
		for (name in Fs.readdirSync(folder)) {
			final path = Path.join(folder, name);
			if (Fs.statSync(path).isDirectory()) {
				addScripts(path, found);
			} else if (StringTools.endsWith(name, ".js.map")) {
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
				version: about.string("version", code),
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
		for (line in ~/\r?\n/g.split(StringTools.rtrim(stack))) {
			out.push(line);
			if (!PLACE.match(line)) {
				continue;
			}
			final address = PLACE.matched(1);
			final version = VERSION.match(address) ? VERSION.matched(1) : null;
			final script = scriptAt(address, version, scripts);
			if (script == null) {
				continue;
			}
			own = true;
			final indent = ~/^\s*/;
			indent.match(line);
			if (version != null && version != script.version) {
				out.push(indent.matched(0) + ARROW + "not known: the site runs another build of this script");
				other = "the site runs another build of " + script.script + " (version " + version + ") than the source maps are of (version "
					+ script.version + ")";
				continue;
			}
			if (version == null) {
				note("The address of " + script.script + " has no `ver=`, so wphx cannot tell whether the site runs this build.");
			}
			final origin = script.map.find(number(PLACE.matched(2)) - 1, number(PLACE.matched(3)) - 1);
			if (origin == null) {
				out.push(indent.matched(0) + ARROW + "no source line is known for this place");
				continue;
			}
			final source = script.map.sources[origin.source];
			final position = ":" + (origin.line + 1) + ":" + (origin.column + 1);
			final project = EditorSourceMap.SCHEME + script.plugin + "/";
			if (StringTools.startsWith(source, EditorSourceMap.PACKAGES)) {
				out.push(indent.matched(0) + ARROW + source.substr(EditorSourceMap.PACKAGES.length) + position + " (npm package)");
				continue;
			}
			if (!StringTools.startsWith(source, project)) {
				out.push(indent.matched(0) + ARROW + source.substr(EditorSourceMap.SDK.length) + position + " (WordPressHx, Genes or Haxe)");
				continue;
			}
			final path = source.substr(project.length);
			out.push(indent.matched(0) + ARROW + path + position);
			if (first == null) {
				first = path + position;
			}
			if (changed(path)) {
				note(path + " has changed since the last build, so this can be another line now. Run wphx build, and repeat the error with the new build.");
			}
		}
		out.push("");
		if (first != null) {
			out.push("First place in your code: " + first);
		} else if (!own) {
			out.push("No line of this stack is in a script of "
				+ scripts[0].plugin +
					(PLACE.match(stack) ? "." : ": it has no address with a line and a column. Copy the complete error from the browser's console."));
		} else if (other == null) {
			out.push("No line of this stack is in your code; the error is in code that your code or WordPress calls.");
		}
		return {text: out.concat(notes).join("\n") + "\n", other: other};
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
