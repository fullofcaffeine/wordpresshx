package semantics;

/** UInt is a core type with unsigned operators, so it is not treated as Int. **/
class Main {
	static function keep(value:UInt):UInt {
		return value;
	}

	public static function main():Void {
		Sys.println("uint-signature:stock-pass");
	}
}
