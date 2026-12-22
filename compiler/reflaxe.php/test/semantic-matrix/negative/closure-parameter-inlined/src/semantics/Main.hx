package semantics;

class Main {
	public static function main():Void {
		Sys.println(wrapped("k"));
	}

	static inline function angled(value:String):String {
		var text = "<" + value;
		if (value == "") {
			text = "-";
		}
		return text + ">";
	}

	/** Haxe copies `angled` and its local `text` into the closure, where PHP would replace the parameter. */
	static function wrapped(end:String):String {
		final add = function(text:String):String {
			final first = angled("c" + end);
			return first + text + end;
		};
		return add("outer");
	}
}
