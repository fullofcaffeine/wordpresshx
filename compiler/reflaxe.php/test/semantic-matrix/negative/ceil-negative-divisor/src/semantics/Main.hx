package semantics;

class Main {
	public static function main():Void {
		Sys.println("" + pages(9, 2));
	}

	static function pages(count:Int, each:Int):Int {
		return each != 0 ? Math.ceil(count / each) : 0;
	}
}
