package semantics;

/** haxe.Int32 is an abstract over Int with its own operators, so it is not treated as Int. **/
class Main {
	static function keep(value:haxe.Int32):haxe.Int32 {
		return value;
	}

	public static function main():Void {
		Sys.println("int32-abstract-over-int:stock-pass");
	}
}
