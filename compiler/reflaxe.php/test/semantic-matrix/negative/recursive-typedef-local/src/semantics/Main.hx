package semantics;

/** A recursive typedef is not Array<Int>; it must fail with a positioned error, not overflow the compiler's stack. **/
typedef Rec = Array<Rec>;

class Main {
	public static function main():Void {
		final nested:Rec = [];
		Sys.println("recursive-typedef-local:stock-pass");
	}
}
