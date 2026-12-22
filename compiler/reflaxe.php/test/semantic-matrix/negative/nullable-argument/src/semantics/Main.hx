package semantics;

class Main {
	public static function main():Void {
		show(1, found(2));
	}

	static function found(count:Int):Null<String> {
		return count == 0 ? null : "found";
	}

	static function show(count:Int, text:String):Void {
		Sys.println(text + count);
	}
}
