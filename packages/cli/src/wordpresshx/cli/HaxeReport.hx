package wordpresshx.cli;

import wordpresshx.cli.SourcePosition.SourceOrigin;

/** One error of a Haxe compiler's report: its position, if Haxe gave one, its message, and the `... ` lines that follow it. **/
class HaxeError {
	public final position:Null<SourcePosition>;
	public final message:String;
	public final notes:Array<String>;

	public function new(position:Null<SourcePosition>, message:String) {
		this.position = position;
		this.message = message;
		this.notes = [];
	}
}

/** Where a file that Haxe named is, for the diagnostic: the path to show and its origin. **/
typedef HaxeLocation = {
	final path:String;
	final origin:SourceOrigin;
}

/**
	Reads the errors out of what a Haxe 4.3 compile printed.

	Haxe prints a positioned error as `file:line: characters a-b : message`,
	or `file:line: lines a-b : message` when the range spans lines, and a
	positionless one as the message alone. A message of several lines, and
	the notes Haxe adds to an error (`For function argument 'x'`), come on
	their own lines, with the same position and the message starting with
	`... `. Warnings (` : Warning : `) are not errors.

	`locate` turns the file as Haxe printed it into the path to show and its
	origin; it is a parameter so that this class has no file system access.
**/
class HaxeReport {
	static final POSITIONED = ~/^(.+?):([0-9]+): (characters?|lines) ([0-9]+)(?:-([0-9]+))? : (.*)$/;
	static inline final CONTINUATION = "... ";

	public static function read(output:String, locate:String->HaxeLocation):Array<HaxeError> {
		final errors:Array<HaxeError> = [];
		for (raw in output.split("\n")) {
			final line = StringTools.rtrim(raw);
			if (StringTools.trim(line).length == 0 || line.indexOf(" : Warning : ") >= 0) {
				continue;
			}
			final previous = errors.length == 0 ? null : errors[errors.length - 1];
			if (POSITIONED.match(line)) {
				final message = POSITIONED.matched(6);
				if (previous != null && StringTools.startsWith(message, CONTINUATION)) {
					previous.notes.push(message.substr(CONTINUATION.length));
					continue;
				}
				errors.push(new HaxeError(position(POSITIONED.matched(1), POSITIONED.matched(2), POSITIONED.matched(3), POSITIONED.matched(4),
					POSITIONED.matched(5), locate),
					message));
				continue;
			}
			final text = StringTools.trim(line);
			if (previous != null && (StringTools.startsWith(text, CONTINUATION) || StringTools.isSpace(line, 0))) {
				previous.notes.push(StringTools.startsWith(text, CONTINUATION) ? text.substr(CONTINUATION.length) : text);
				continue;
			}
			errors.push(new HaxeError(null, text));
		}
		return errors;
	}

	static function position(file:String, lineText:String, kind:String, startText:String, endText:Null<String>, locate:String->HaxeLocation):SourcePosition {
		final location = locate(file);
		final line = number(lineText);
		final start = number(startText);
		final end = endText == null ? null : number(endText);
		return kind == "lines" ? new SourcePosition(location.path, location.origin, start, null, end == null ? start : end,
			null) : new SourcePosition(location.path, location.origin, line, start, line, end);
	}

	static function number(text:String):Int {
		final value = Std.parseInt(text);
		return value == null ? 0 : value;
	}
}
