package semantics;

typedef Count = Int;

/** Following a typedef does not widen the nullable subset: Null<Count> is Null<Int>, which stays rejected. **/
class Main {
	public static function main():Void {
		final missing:Null<Count> = null;
		Sys.println("nullable-typedef-int-local:stock-pass");
	}
}
