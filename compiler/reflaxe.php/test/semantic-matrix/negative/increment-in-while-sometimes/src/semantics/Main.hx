package semantics;

class Main {
	public static function main():Void {
		Sys.println(label(3, true));
	}

	static function label(count:Int, open:Bool):String {
		var text = "";
		while (open && count-- > 0) {
			text += count;
		}
		return text + count;
	}
}
