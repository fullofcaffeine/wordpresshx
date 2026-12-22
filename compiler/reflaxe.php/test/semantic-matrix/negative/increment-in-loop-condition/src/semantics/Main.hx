package semantics;

class Main {
	public static function main():Void {
		Sys.println(label(2));
	}

	static function label(count:Int):String {
		var text = "";
		while (count-- > 0) {
			text += count;
		}
		return text;
	}
}
