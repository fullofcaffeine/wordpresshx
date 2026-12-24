package wordpresshx.api._internal;

/**
	What `fire` and `apply` of a plugin's own hook expand to a call of in a
	compile that does not write PHP: the typing compile, the Haxe interpreter
	of `wphx test`, and the compile of the markup package, which refuses it
	(`WordPress.rejectApiInMarkup`).
**/
final class FiredHooks {
	/** Where no WordPress runs nothing listens: an action has no effect, and a filter's value stays as it is. */
	public static function unheard():Void {}
}
