package differential;

/**
	Interpreter model of the PHP functions Main calls, for the inputs it uses:
	`str_repeat` repeats the text; `substr` with a non-negative offset and
	length within the text takes that slice; `sprintf` replaces `%1$d` with
	the decimal integer, `%2$s`/`%1$s` with the text, and `%%` with `%`.
**/
class Native {
	public static function repeat(text:String, times:Int):String {
		var result = "";
		for (_ in 0...times) {
			result += text;
		}
		return result;
	}

	public static function slice(text:String, offset:Int, length:Int):String {
		return text.substr(offset, length);
	}

	public static function formatInt(format:String, value:Int):String {
		return StringTools.replace(StringTools.replace(format, "%1$d", Std.string(value)), "%%", "%");
	}

	public static function formatPair(format:String, word:String, count:Int):String {
		return StringTools.replace(StringTools.replace(StringTools.replace(format, "%1$s", word), "%2$d", Std.string(count)), "%%", "%");
	}
}
