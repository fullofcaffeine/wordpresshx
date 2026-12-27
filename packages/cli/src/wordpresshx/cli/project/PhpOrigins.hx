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
	compilers know the lines: stock Haxe writes a comment before each
	statement (`fromComments`), and reflaxe.php a file with the ranges of the
	statements beside each class (`fromRanges`). Neither is in the plugin.
**/
class PhpOrigins {
	/**
		The position that Haxe's `Lexer.get_error_pos` writes, as a line of its own: `#/path/Kitchen.hx:12: characters 3-20`,
		`character 3` for a position without a length, which each constructor of an abstract has, `lines 12-14`, or `(unknown)`.
		A macro can name a file of any kind. A string with line breaks has none in the PHP, except in `php.Syntax.code`.
	**/
	static final COMMENT = ~/^\t*#(?:(.+):([0-9]+): (?:characters? [0-9]+(?:-[0-9]+)?|lines [0-9]+-[0-9]+)|\(unknown\))$/;

	/**
		The source without the position comments of stock Haxe, which is what
		it writes with `-D real-position`, and the origin of each line that is
		left.

		A comment is of the statement after it, which ends at the next comment
		of the same indentation or at a line with a smaller one. The blocks in
		the statement have comments of their own, with a larger indentation;
		after such a block, as in `} else if (...)`, the lines are of the
		statement again. Haxe also writes the body of a small function in
		place of its call. When such a statement is not of the project, its
		origin is the statement of the project around it, if there is one.
	**/
	public static function fromComments(source:String, file:(path:String) -> PhpOriginFile):{source:String, origins:Array<Null<PhpOrigin>>} {
		final kept:Array<String> = [];
		final origins:Array<Null<PhpOrigin>> = [];
		final around:Array<{indentation:Int, origin:Null<PhpOrigin>}> = [];
		final leave = (indentation:Int) -> while (around.length > 0 && around[around.length - 1].indentation >= indentation) {
			around.pop();
		};
		for (line in source.split("\n")) {
			var indentation = 0;
			while (StringTools.fastCodeAt(line, indentation) == "\t".code) {
				indentation++;
			}
			if (line.charAt(indentation) == "#" && COMMENT.match(line)) {
				leave(indentation);
				final path = COMMENT.matched(1);
				final own:Null<PhpOrigin> = path == null ? null : {file: file(path), line: (Std.parseInt(COMMENT.matched(2)) ?? 1) - 1};
				final outer = around.length == 0 ? null : around[around.length - 1].origin;
				around.push({
					indentation: indentation,
					origin: own == null || (!own.file.project && outer != null && outer.file.project) ? outer : own});
				continue;
			}
			if (line != "") {
				leave(indentation + 1);
			}
			kept.push(line);
			origins.push(around.length == 0 ? null : around[around.length - 1].origin);
		}
		return {source: kept.join("\n"), origins: origins};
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

	/** The source map of `script`, a file of `slug`, or null when no line of it comes from the project. */
	public static function encode(slug:String, script:String, origins:Array<Null<PhpOrigin>>):Null<String> {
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
			EditorSourceMap.FIELD => OwnershipJson.object(["plugin" => slug, "script" => script])
		])) + "\n";
	}
}
