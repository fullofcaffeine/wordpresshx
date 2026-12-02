package semantics;

/**
	haxe.http.HttpStatus is an enum abstract over Int with `from Int to Int`.
	Its values are fields, so it is not a plain abstract and is not treated as
	Int. (It comes from the standard library, so the rejection comes from the
	type rule itself, not from lowering an application-owned implementation
	class.)
**/
class Main {
	static function keep(status:haxe.http.HttpStatus):haxe.http.HttpStatus {
		return status;
	}

	public static function main():Void {
		Sys.println("enum-abstract-over-int:stock-pass");
	}
}
