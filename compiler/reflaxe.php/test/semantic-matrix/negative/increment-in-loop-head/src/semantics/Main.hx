package semantics;

class Main {
	public static function main():Void {
		Sys.println(label(3));
	}

	static function label(count:Int):String {
		var text = "";
		for (index in 0...count++) {
			text += index;
		}
		return text + count;
	}
}
