package wordpresshx._internal;

/**
	What `wordpresshx.I18n.tr` and `trn` give where no WordPress runs, such as
	the Haxe interpreter of `wphx test`: the English text itself, with each
	numbered placeholder (`%1$s`, `%2$d`) replaced by its value and `%%` by
	`%`, and for `trn` the singular for a count of 1 and the plural otherwise,
	as English plurals work.
**/
final class TextFormat {
	public static function format(text:String, values:Array<String>):String {
		final result = new StringBuf();
		var index = 0;
		while (index < text.length) {
			final character = text.charAt(index);
			if (character != "%") {
				result.add(character);
				index++;
				continue;
			}
			if (text.charAt(index + 1) == "%") {
				result.add("%");
				index += 2;
				continue;
			}
			var end = index + 1;
			while (end < text.length && text.charCodeAt(end) >= "0".code && text.charCodeAt(end) <= "9".code) {
				end++;
			}
			final number = Std.parseInt(text.substring(index + 1, end));
			final kind = text.charAt(end + 1);
			if (number != null && number >= 1 && number <= values.length && text.charAt(end) == "$" && (kind == "s" || kind == "d")) {
				result.add(values[number - 1]);
				index = end + 2;
			} else {
				result.add(character);
				index++;
			}
		}
		return result.toString();
	}

	public static function plural(count:Int, single:String, plural:String):String {
		return count == 1 ? single : plural;
	}
}
