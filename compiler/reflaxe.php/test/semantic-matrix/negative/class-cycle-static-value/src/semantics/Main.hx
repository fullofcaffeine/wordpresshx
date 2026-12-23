package semantics;

class Main {
	public static final first:String = Other.name();

	public static function main():Void {
		Sys.println(first);
	}
}

class Other {
	public static function name():String {
		return "after " + Main.first;
	}
}
