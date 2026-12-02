package semantics;

/** A plain abstract over an array of itself is followed once and rejected with a positioned error. **/
abstract RecA(Array<RecA>) from Array<RecA> to Array<RecA> {}

class Main {
	public static function main():Void {
		final nested:RecA = [];
		Sys.println("recursive-abstract-local:stock-pass");
	}
}
