package semantics;

/** An abstract with an operator overload is not a plain abstract, so it is not treated as Int. **/
abstract Doubled(Int) from Int to Int {
	@:op(A * B) static function times(left:Doubled, right:Int):Doubled;
}

class Main {
	static function make(seed:Int):Doubled {
		return seed;
	}

	public static function main():Void {
		Sys.println("operator-abstract-over-int:stock-pass");
	}
}
