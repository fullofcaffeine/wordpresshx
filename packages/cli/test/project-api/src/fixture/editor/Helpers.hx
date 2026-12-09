package fixture.editor;

/**
	Browser helpers. The stub scan reads `static` followed by the member's
	kind, so it misses `split`, which has conditional compilation between them.
**/
final class Helpers {
	public static function label():String {
		return "label";
	}

	public static #if js inline #end function split():Int {
		return 1;
	}
}
