package differential;

using StringTools;

/** Texts with characters of one to four bytes, and places before, in and after them. **/
final class Texts {
	public static function show():Void {
		final texts = ["", "a", "aé😀d", "ÉCOLE straße", "Ωμέγα Жук", "a,b,,c"];
		final places = [-9, -4, -2, -1, 0, 1, 2, 4, 9];
		for (text in texts) {
			Steps.print('"$text" ' + text.toUpperCase() + " " + text.toLowerCase());
			for (place in places) {
				Steps.print('  $place ' + text.charAt(place) + "|" + text.substr(place) + "|" + text.substring(place));
				for (other in places) {
					Steps.print('    $other ' + text.substr(place, other) + "|" + text.substring(place, other) + "|" + text.substring(0, other));
				}
			}
			for (part in ["", "a", "é", "😀", ",", ",,", "ß", "aé😀d", "e"]) {
				Steps.print('  "$part" ' + text.indexOf(part) + yes(text.contains(part)) + yes(text.indexOf(part) == -1) + yes(text.startsWith(part))
					+ yes(text.endsWith(part)) + " " + text.split(part).length + ":" + text.split(part).join("/") + " " + text.replace(part, "-") + " "
					+ text.lpad(part, 7));
			}
			Steps.print("  written " + text.charAt(0) + text.substring(1, 3) + "|" + text.substring(3, 1) + "|" + text.substring(-1, 2) + "|"
				+ text.substr(-3, 2) + "|" + yes(text.startsWith("a")) + yes(text.endsWith("d")) + yes(text.endsWith("😀d")) + yes(text.contains("é"))
				+ yes(text.startsWith("")) + yes(text.endsWith("")) + yes(text.indexOf("a") < 0) + "|" + text.split(",").length + "|" + text.replace("é", "")
				+ "|" + text.lpad("*", 3) + "|" + text.lpad("", 3));
		}
		for (padded in [" \t\n\r\x0b\x0c x \x0c\x0b", "\u00a0x\u00a0", "\x00x", "   "]) {
			Steps.print("trim " + padded.trim().length + padded.ltrim().length + padded.rtrim().length);
		}
		for (number in [0, 7, -7, 123]) {
			Steps.print("pad " + Std.string(number).lpad("0", 3) + Std.string(number).lpad("ab", 4) + Std.string(number).lpad("0", -1));
		}
		Steps.print("order "
			+ Steps.say("a-b").replace("-", "+")
			+ yes(StringTools.contains(Steps.say("ab"), Steps.say("b")))
			+ Steps.say("a,b").split(Steps.say(",")).length);
		for (index in 0..."éa".length) {
			Steps.print("at " + "éa".charAt(index));
		}
		Steps.print(yes("Ab".toLowerCase() == "ab") + yes("x" + "y".toUpperCase() == "xY"));
	}

	static function yes(value:Bool):String {
		return value ? " y" : " n";
	}
}
