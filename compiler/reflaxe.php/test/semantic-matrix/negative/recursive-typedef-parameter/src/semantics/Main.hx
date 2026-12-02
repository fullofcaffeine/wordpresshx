package semantics;

/** A recursive typedef in a signature fails at the method, not with a compiler stack overflow. **/
typedef Rec = Array<Rec>;

class Main {
	static function size(nested:Rec):Int {
		return 1;
	}

	public static function main():Void {
		Sys.println("recursive-typedef-parameter:stock-pass");
	}
}
