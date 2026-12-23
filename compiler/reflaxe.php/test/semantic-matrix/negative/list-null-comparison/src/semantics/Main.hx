package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + size(["a"]));
	}

	static function size(names:Array<String>):Int {
		return names == null ? 0 : names.length;
	}
}
