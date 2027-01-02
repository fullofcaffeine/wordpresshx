package wordpresshx.cli;

import wordpresshx.cli.SourcePosition.SourceOrigin;

/** A `... ` line that Haxe adds to an error, with the position Haxe gave it (often another place, such as `Base field is defined here`). **/
class HaxeNote {
	public final position:Null<SourcePosition>;
	public final message:String;

	public function new(position:Null<SourcePosition>, message:String) {
		this.position = position;
		this.message = message;
	}
}

/**
	One error or warning in a Haxe compiler's report: its position, if Haxe gave one, its
	message, and the `... ` lines that follow it.

	A compile-time check of WordPressHx (`wordpresshx._internal.PluginErrors`)
	writes its message as `WPHX7001: <problem>. Fix: <fix>.`; such an error
	also has its `code`, its `problem` without the code and the fix, and its
	`fix`. Only a message that starts with `WPHX`, four digits, a colon and a
	space has a code; any other code-like text, such as the Gutenberg
	profile's `WPX3207: ...`, stays part of the message.
**/
class HaxeError {
	static final CODED = ~/^(WPHX[0-9]{4}): (.+)$/;
	static inline final FIX = ". Fix: ";

	public final position:Null<SourcePosition>;

	/** The message as Haxe printed it. */
	public final message:String;

	/** The `WPHXnnnn` code at the start of the message, or null. */
	public final code:Null<String>;

	/** The message without its code and fix, ending with the problem's period; the whole message when it has no code. */
	public final problem:String;

	/** The sentence after `. Fix: ` in a message with a code, or null. */
	public final fix:Null<String>;

	public final notes:Array<HaxeNote>;

	public function new(position:Null<SourcePosition>, message:String) {
		this.position = position;
		this.message = message;
		this.notes = [];
		if (CODED.match(message)) {
			final rest = CODED.matched(2);
			final fixAt = rest.lastIndexOf(FIX);
			this.code = CODED.matched(1);
			this.problem = fixAt < 0 ? rest : rest.substr(0, fixAt + 1);
			this.fix = fixAt < 0 ? null : rest.substr(fixAt + FIX.length);
		} else {
			this.code = null;
			this.problem = message;
			this.fix = null;
		}
	}
}

/** Where a file that Haxe named is: the path for machine output, the path for a terminal, and its origin (SourcePosition). **/
typedef HaxeLocation = {
	final path:String;
	final display:String;
	final origin:SourceOrigin;
}

/**
	Separates errors and warnings on Haxe 4.3 stderr, keeping notes with their report.

	Haxe prints a positioned report as `file:line: characters a-b : message`,
	or `file:line: lines a-b : message` when the range spans lines, and a
	positionless one as the message alone or after `(unknown) : `. A message
	of several lines, and the notes Haxe adds to an error (`For function
	argument 'x'`, `Base field is defined here`), come on their own lines,
	each with its own position, the message starting with `... `. A warning
	(`Warning : ...`) is not an error, and neither are the `... ` lines that
	continue it.

	`locate` turns the file as Haxe printed it into a location; it is a
	parameter so that this class has no file system access.
**/
class HaxeReport {
	static final POSITIONED = ~/^(.+?):([0-9]+): (characters?|lines) ([0-9]+)(?:-([0-9]+))? : (.*)$/;
	static inline final CONTINUATION = "... ";
	static inline final UNKNOWN = "(unknown) : ";
	static inline final WARNING = "Warning : ";

	public static function read(output:String, locate:String->HaxeLocation):{errors:Array<HaxeError>, warnings:Array<HaxeError>} {
		final errors:Array<HaxeError> = [];
		final warnings:Array<HaxeError> = [];
		var current:Null<HaxeError> = null;
		for (raw in output.split("\n")) {
			final line = StringTools.rtrim(raw);
			if (StringTools.trim(line).length == 0) {
				continue;
			}
			final positioned = !StringTools.startsWith(line, UNKNOWN)
				&& POSITIONED.match(line)
				&& POSITIONED.matched(1).indexOf(" : ") < 0;
			final position = positioned ? position(POSITIONED.matched(1), POSITIONED.matched(2), POSITIONED.matched(3), POSITIONED.matched(4),
				POSITIONED.matched(5), locate) : null;
			final text = positioned ? POSITIONED.matched(6) : StringTools.startsWith(line, UNKNOWN) ? line.substr(UNKNOWN.length) : StringTools.trim(line);
			final continuation = StringTools.startsWith(text, CONTINUATION) || (!positioned && StringTools.isSpace(line, 0));
			if (continuation && current != null) {
				current.notes.push(new HaxeNote(position, StringTools.startsWith(text, CONTINUATION) ? text.substr(CONTINUATION.length) : text));
				continue;
			}
			if (StringTools.startsWith(text, WARNING)) {
				current = new HaxeError(position, text.substr(WARNING.length));
				warnings.push(current);
			} else {
				current = new HaxeError(position, text);
				errors.push(current);
			}
		}
		return {errors: errors, warnings: warnings};
	}

	static function position(file:String, lineText:String, kind:String, startText:String, endText:Null<String>, locate:String->HaxeLocation):SourcePosition {
		final location = locate(file);
		final line = number(lineText);
		final start = number(startText);
		final end = endText == null ? null : number(endText);
		return kind == "lines" ? new SourcePosition(location.path, location.display, location.origin, start, null, end == null ? start : end,
			null) : new SourcePosition(location.path, location.display, location.origin, line, start, line, end);
	}

	static function number(text:String):Int {
		final value = Std.parseInt(text);
		return value == null ? 0 : value;
	}
}
