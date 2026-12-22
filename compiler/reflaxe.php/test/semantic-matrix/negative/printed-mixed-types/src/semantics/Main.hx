package semantics;

class Main {
	public static function main():Void {
		show(true, 2);
	}

	static function show(ready:Bool, count:Int):Void {
		Sys.println(ready ? 1 + count : "none");
	}
}
