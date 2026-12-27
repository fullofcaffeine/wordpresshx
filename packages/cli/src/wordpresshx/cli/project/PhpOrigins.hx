package wordpresshx.cli.project;

import wordpresshx.cli.CanonicalJson;
import wordpresshx.cli.SourceMapData;
import wordpresshx.cli.closedjson.JsonReader;
import wordpresshx.cli.project.ProjectJson as OwnershipJson;

/** The Haxe file that a line of generated PHP comes from. */
typedef PhpOriginFile = {
	/** The path from the project root for a file of the project, and from the class path for any other. */
	final path:String;

	final project:Bool;
}

/** Where a line of generated PHP comes from; `line` counts from 0. */
typedef PhpOrigin = {
	final file:PhpOriginFile;
	final line:Int;
}

/**
	The Haxe line of each line of a generated PHP file, for `wphx trace`.

	PHP names only the line of an error, so a map needs no columns. Both
	compilers write what is needed beside each class: stock Haxe a source map
	(`fromHaxe`), and reflaxe.php a file with the ranges of the statements
	(`fromRanges`). Neither is in the plugin.
**/
class PhpOrigins {
	/** The indentation of a function in the PHP of stock Haxe. */
	static inline final FUNCTION = 1;

	/**
		The origins of a class of stock Haxe, from the map that it writes with
		`-D source-map`: of each line, the first place in the project.

		Haxe also writes the body of a small function in place of its call. A
		line of such a body that has no place in the project gets the one of
		the statement around it, if that is of the project: a line above it
		in the same function, with a smaller indentation.
	**/
	public static function fromHaxe(map:SourceMapData, source:String, file:(path:String) -> PhpOriginFile):Array<Null<PhpOrigin>> {
		final files = [for (path in map.sources) file(path)];
		final around:Array<{indentation:Int, origin:PhpOrigin}> = [];
		return [
			for (index => text in source.split("\n")) {
				var first:Null<PhpOrigin> = null;
				if (index < map.lines.length) {
					for (segment in map.lines[index]) {
						final from = segment.origin;
						if (from != null && (first == null || (!first.file.project && files[from.source].project))) {
							first = {file: files[from.source], line: from.line};
						}
					}
				}
				var indentation = 0;
				while (StringTools.fastCodeAt(text, indentation) == "\t".code) {
					indentation++;
				}
				if (indentation <= FUNCTION) {
					// An empty line, which is before each function and static field, or the function itself.
					around.resize(0);
				} else if (first != null) {
					while (around.length > 0 && around[around.length - 1].indentation >= indentation) {
						around.pop();
					}
					if (first.file.project) {
						around.push({indentation: indentation, origin: first});
					} else if (around.length > 0) {
						first = around[around.length - 1].origin;
					}
				}
				first;
			}
		];
	}

	/** The origins of a reflaxe.php class with `lines` lines, from its range map: of each line, the innermost range that it is in. */
	public static function fromRanges(map:JsonReader, lines:Int, code:String, file:(path:String) -> PhpOriginFile):Array<Null<PhpOrigin>> {
		final sources = [
			for (source in objects(map, "sources", code))
				source.string("id", code) => file(source.string("path", code))
		];
		final origins:Array<Null<PhpOrigin>> = [for (_ in 0...lines) null];
		final depths = [for (_ in 0...lines) -1];
		for (mapping in objects(map, "mappings", code)) {
			final depth = mapping.integer("structuralDepth", code);
			final generated = mapping.object("generatedSpan", code);
			final from = mapping.object("origin", code);
			final source = sources.get(from.string("sourceId", code));
			if (source == null) {
				continue;
			}
			final origin:PhpOrigin = {file: source, line: line(from.object("sourceSpan", code), "start", code)};
			for (index in line(generated, "start", code)...line(generated, "end", code) + 1) {
				if (index < lines && depth >= depths[index]) {
					depths[index] = depth;
					origins[index] = origin;
				}
			}
		}
		return origins;
	}

	static function objects(json:JsonReader, field:String, code:String):Array<JsonReader> {
		return [
			for (value in json.array(field, code))
				JsonReader.from(value, "the range map's " + field, code)
		];
	}

	static function line(span:JsonReader, end:String, code:String):Int {
		return span.object(end, code).integer("line", code) - 1;
	}

	/** The source map of `script`, a file of the plugin or theme `slug`, or null when no line of it comes from the project. */
	public static function encode(theme:Bool, slug:String, script:String, origins:Array<Null<PhpOrigin>>):Null<String> {
		if (!Lambda.exists(origins, origin -> origin != null && origin.file.project)) {
			return null;
		}
		final sources:Array<String> = [];
		final lines:Array<Array<MapSegment>> = [
			for (origin in origins) {
				if (origin == null) {
					[];
				} else {
					final name = (origin.file.project ? EditorSourceMap.SCHEME + slug + "/" : EditorSourceMap.SDK) + origin.file.path;
					if (!sources.contains(name)) {
						sources.push(name);
					}
					[
						{
							column: 0,
							origin: {
								source: sources.indexOf(name),
								line: origin.line,
								column: 0,
								name: null
							}
						}
					];
				}
			}
		];
		return CanonicalJson.encode(OwnershipJson.object([
			"version" => 3,
			"file" => script.substr(script.lastIndexOf("/") + 1),
			"sources" => sources,
			"names" => ([] : Array<String>),
			"mappings" => new SourceMapData(sources, [], lines).encode(),
			EditorSourceMap.FIELD => OwnershipJson.object(["plugin" => slug, "script" => script, "theme" => theme])
		])) + "\n";
	}
}
