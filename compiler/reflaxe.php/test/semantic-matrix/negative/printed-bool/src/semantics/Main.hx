package semantics;

class Main {
	public static function main():Void {
		show(2);
	}

	static function show(count:Int):Void {
		Sys.println(count + 1 == 3);
	}
}
