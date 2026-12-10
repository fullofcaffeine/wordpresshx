package wordpresshx.cli;

/**
	Finds the absolute paths in a text, such as a compiler's message, and
	replaces each with the name that `name` gives it (MachinePaths); a path
	that `name` gives no name stays as it is.

	A path starts with `/`, a drive (`C:\` or `C:/`), `\\` or `~/`, at the
	start of the text or after a space, a quote, a backtick, an opening
	bracket, `=`, `,`, `;` or `:` (as in `PATH=/usr/bin:/bin`). So a URL
	(`http://host/path`), a relative path (`src/a/B.hx`) and a path below a
	named root (`<haxe-std>/StdTypes.hx`) do not start one; a `file://` URL
	of a path is replaced whole by the path's name. A path ends before a
	space, a quote, a backtick, a bracket, `<`, `>`, `|`, `;` or `:` (Haxe
	writes `file:line:`), and before a comma that a space, the end or
	another path follows: a haxelib version directory such as `4,0,0-beta`
	stays in its path. The periods that end a path belong to the sentence.
	A path that starts with one of `roots` runs on after that root, so a
	root with a space in it, such as a home folder, does not split the path
	in two.

	It has no file system access, so the Haxe interpreter tests it
	(test/haxe-report).
**/
class PathText {
	static inline final STARTS_AFTER = " \t\r\n\"'`([{=,;:";
	static inline final ENDS_AT = " \t\r\n\"'`()[]{}<>|;:";
	static inline final FILE_URL = "file://";

	public static function rewrite(text:String, roots:Array<String>, name:String->Null<String>):String {
		final result = new StringBuf();
		var copied = 0;
		var index = 0;
		while (index < text.length) {
			final url = fileUrl(text, index);
			final from = url ? index + FILE_URL.length : index;
			final end = url || starts(text, index) ? pathEnd(text, from, roots) : index;
			final replacement = end > from ? name(text.substring(from, end)) : null;
			if (replacement == null) {
				index++;
				continue;
			}
			result.add(text.substring(copied, index));
			result.add(replacement);
			copied = end;
			index = end;
		}
		result.add(text.substr(copied));
		return result.toString();
	}

	static function starts(text:String, index:Int):Bool {
		if (!boundary(text, index)) {
			return false;
		}
		final first = text.charAt(index);
		final second = text.charAt(index + 1);
		final third = text.charAt(index + 2);
		return (first == "/" && second.length == 1 && second != "/" && ENDS_AT.indexOf(second) < 0)
			|| (first == "\\" && second == "\\")
			|| (first == "~" && (second == "/" || second == "\\"))
			|| (letter(first) && second == ":" && (third == "\\" || third == "/"));
	}

	/** A `file://` URL of an absolute POSIX path starts at `index`. */
	static function fileUrl(text:String, index:Int):Bool {
		return boundary(text, index) && text.substr(index, FILE_URL.length) == FILE_URL && text.charAt(index + FILE_URL.length) == "/";
	}

	static function boundary(text:String, index:Int):Bool {
		return index == 0 || STARTS_AFTER.indexOf(text.charAt(index - 1)) >= 0;
	}

	/** The index just after the path that starts at `index`. */
	static function pathEnd(text:String, index:Int, roots:Array<String>):Int {
		final first = text.charAt(index);
		var end = index + (text.charAt(index + 1) == ":" ? 3 : first == "\\" || first == "~" ? 2 : 1);
		for (root in roots) {
			final after = text.charAt(index + root.length);
			if (index + root.length > end
				&& text.substr(index, root.length) == root
				&& (after.length == 0 || after == "/" || after == "\\" || ENDS_AT.indexOf(after) >= 0)) {
				end = index + root.length;
			}
		}
		while (end < text.length && ENDS_AT.indexOf(text.charAt(end)) < 0 && !listComma(text, end)) {
			end++;
		}
		while (end > index + 1 && text.charAt(end - 1) == ".") {
			end--;
		}
		return end;
	}

	/** A comma at `index` that separates the path from what follows: a space, the end of the text, or another path. */
	static function listComma(text:String, index:Int):Bool {
		final next = text.charAt(index + 1);
		return text.charAt(index) == "," && (next.length == 0 || StringTools.isSpace(next, 0) || next == "/" || next == "\\");
	}

	static function letter(character:String):Bool {
		final code = character.length == 1 ? character.charCodeAt(0) : null;
		return code != null && ((code >= "A".code && code <= "Z".code) || (code >= "a".code && code <= "z".code));
	}
}
