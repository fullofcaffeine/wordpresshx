package wordpresshx.cli.project.development;

import js.node.Buffer;
import js.node.Fs;
import js.node.Path;
import wordpresshx.cli.CanonicalJson;
import wordpresshx.cli.closedjson.JsonParser;
import wordpresshx.cli.closedjson.JsonReader;
import wordpresshx.cli.closedjson.JsonValue;
import wordpresshx.cli.project.EditorSourceMap;
import wordpresshx.cli.project.ProjectFiles;

/** One file of the plugin's copy, by its path in the plugin. */
typedef CopiedFile = {
	final relative:String;
	final bytes:Buffer;
}

/**
	What a browser's developer tools need to show the Haxe code of the site
	that `wphx dev` runs: they find a source map through a comment at the end
	of the script, and cannot read files of the project themselves.

	So the site's copy of the plugin (PluginGenerations), and only that copy,
	has the comment in each script and the build's map beside it
	(EditorSourceMap), with the text of the project's files in it. The tools
	then show errors and breakpoints in Haxe, with the text that was built.
	The code of npm packages and of WordPressHx has no text, and stands in the
	map's `ignoreList`: the tools fold its lines of a stack and step over it.
	`build/` and the ZIP stay as they are, and the script's version too, so
	`wphx trace` reads the site's errors as any other.
**/
class DeveloperToolMaps {
	/** `files` with the maps of `folder`, both below `projectRoot`; a script without a map stays as it is. */
	public static function add(projectRoot:String, folder:String, files:Array<CopiedFile>):Array<CopiedFile> {
		final result:Array<CopiedFile> = [];
		for (file in files) {
			final map = folder + "/" + file.relative + ".map";
			if (!StringTools.endsWith(file.relative, ".js") || !ProjectFiles.existsRegular(projectRoot, map)) {
				result.push(file);
				continue;
			}
			final name = Path.basename(file.relative) + ".map";
			result.push({
				relative: file.relative,
				bytes: Buffer.concat([file.bytes, Buffer.from("\n//# sourceMappingURL=" + name + "\n", "utf8")])
			});
			result.push({
				relative: file.relative + ".map",
				bytes: Buffer.from(withText(projectRoot, Fs.readFileSync(Path.join(projectRoot, map), "utf8")), "utf8")
			});
		}
		return result;
	}

	static function withText(projectRoot:String, map:String):String {
		final code = "WPHX2335";
		final value = JsonParser.parse(map);
		final json = JsonReader.from(value, "the source map", code);
		final project = EditorSourceMap.SCHEME + json.object(EditorSourceMap.FIELD, code).string("plugin", code) + "/";
		final texts:Array<JsonValue> = [];
		final others:Array<JsonValue> = [];
		for (source in json.array("sources", code)) {
			switch source {
				case StringValue(name) if (StringTools.startsWith(name, project)):
					texts.push(text(projectRoot, name.substr(project.length)));
				case _:
					others.push(NumberValue(Std.string(texts.length)));
					texts.push(NullValue);
			}
		}
		return switch value {
			case ObjectValue(fields): CanonicalJson.encode(ObjectValue(fields.concat([
					{name: "sourcesContent", value: ArrayValue(texts)},
					{name: "ignoreList", value: ArrayValue(others)}
				]))) + "\n";
			case _: map;
		};
	}

	/** The text of a project file, or null when it was deleted since the build. */
	static function text(projectRoot:String, path:String):JsonValue {
		return ProjectFiles.existsRegular(projectRoot, path) ? StringValue(Fs.readFileSync(Path.join(projectRoot, path), "utf8")) : NullValue;
	}
}
