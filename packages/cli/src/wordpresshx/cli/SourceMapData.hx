package wordpresshx.cli;

import wordpresshx.cli.closedjson.JsonParser;
import wordpresshx.cli.closedjson.JsonReader;
import wordpresshx.cli.closedjson.JsonValue;

/** Where a piece of generated code comes from; the line and the column count from 0, as in the map. */
typedef MapOrigin = {
	/** The place of the file in `SourceMapData.sources`. */
	final source:Int;

	final line:Int;
	final column:Int;

	/** The place of the original name in `SourceMapData.names`, or null when it has the same name or none. */
	final name:Null<Int>;
}

/** The start of a piece of generated code; `origin` is null for code that comes from no source. */
typedef MapSegment = {
	final column:Int;
	final origin:Null<MapOrigin>;
}

/** A Source Map v3 of one file, with its mappings decoded by generated line. */
class SourceMapData {
	static final BASE64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

	public final sources:Array<String>;
	public final names:Array<String>;
	public final lines:Array<Array<MapSegment>>;

	public function new(sources:Array<String>, names:Array<String>, lines:Array<Array<MapSegment>>) {
		this.sources = sources;
		this.names = names;
		this.lines = lines;
	}

	/** Read a map; text that is none fails with an exception. */
	public static function parse(text:String, label:String, code:String):SourceMapData {
		return read(JsonReader.from(JsonParser.parse(text), label, code), code);
	}

	public static function read(json:JsonReader, code:String):SourceMapData {
		final sources = texts(json, "sources", code);
		final names = texts(json, "names", code);
		return new SourceMapData(sources, names, decode(json.string("mappings", code), sources.length, names.length));
	}

	/** Not `JsonReader.strings`, which takes ASCII only: the names of files and variables can have any letter. */
	static function texts(json:JsonReader, field:String, code:String):Array<String> {
		return [
			for (value in json.array(field, code))
				switch value {
					case StringValue(text):
						text;
					case _:
						throw new JsonReadError(code, "a source map's " + field + " must be strings");
				}
		];
	}

	/** Where the code at a generated place comes from: the origin of the last piece that starts there or before it, on the same line. */
	public function find(line:Int, column:Int):Null<MapOrigin> {
		var found:Null<MapSegment> = null;
		if (line >= 0 && line < lines.length) {
			for (segment in lines[line]) {
				if (segment.column > column) {
					break;
				}
				found = segment;
			}
		}
		return found == null ? null : found.origin;
	}

	static function decode(mappings:String, sources:Int, names:Int):Array<Array<MapSegment>> {
		var source = 0;
		var line = 0;
		var column = 0;
		var name = 0;
		return [
			for (generated in mappings.split(";")) {
				var generatedColumn = 0;
				[
					for (part in generated.split(",")) {
						if (part == "") {
							continue;
						}
						final fields = SourceMapV3.decodeVlqSegment(part);
						Contract.require(fields.length == 1 || fields.length == 4 || fields.length == 5, "a source map segment has an unknown length");
						generatedColumn += fields[0];
						if (fields.length == 1) {
							{column: generatedColumn, origin: null};
						} else {
							source += fields[1];
							line += fields[2];
							column += fields[3];
							if (fields.length == 5) {
								name += fields[4];
							}
							Contract.require(source >= 0 && source < sources && line >= 0 && name >= 0 && (fields.length == 4 || name < names),
								"a source map segment leads out of its map");
							{
								column: generatedColumn,
								// Haxe gives code without a position the file `?` and the column -1. By ECMA-426 that is a piece without an origin.
								origin: column < 0 ? null : {
									source: source,
									line: line,
									column: column,
									name: fields.length == 5 ? name : null
								}
							};
						}
					}
				];
			}
		];
	}

	/** The mappings as the text of a map. */
	public function encode():String {
		var source = 0;
		var line = 0;
		var column = 0;
		var name = 0;
		return [
			for (segments in lines) {
				var generatedColumn = 0;
				[
					for (segment in segments) {
						var text = vlq(segment.column - generatedColumn);
						generatedColumn = segment.column;
						final origin = segment.origin;
						if (origin != null) {
							text += vlq(origin.source - source) + vlq(origin.line - line) + vlq(origin.column - column);
							source = origin.source;
							line = origin.line;
							column = origin.column;
							final originName = origin.name;
							if (originName != null) {
								text += vlq(originName - name);
								name = originName;
							}
						}
						text;
					}
				].join(",");
			}
		].join(";");
	}

	/** A number as base 64 digits of five bits, the lowest first; the sign is the lowest bit. */
	static function vlq(value:Int):String {
		var rest = value < 0 ? (-value << 1) | 1 : value << 1;
		var text = "";
		do {
			final digit = rest & 31;
			rest >>>= 5;
			text += BASE64.charAt(rest > 0 ? digit | 32 : digit);
		} while (rest > 0);
		return text;
	}
}
