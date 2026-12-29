package differential;

/** A comprehension and its enclosing branch can emit identical PHP returns. **/
final class Main {
	public static function main():Void {
		Sys.println(label(["tea"], "tea", "!"));
		Sys.println(label(["cake"], "cake", "!"));
		Sys.println(label([], "none", "!"));
	}

	static function label(names:Array<String>, name:String, suffix:String):String {
		if (names.length == 0) {
			return "-";
		} else if ([for (name in names) name + suffix].join("") == "tea!") {
			return name + suffix;
		}
		return name;
	}
}
