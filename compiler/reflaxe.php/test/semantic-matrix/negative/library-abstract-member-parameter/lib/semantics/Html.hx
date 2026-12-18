package semantics;

/**
	On a library class path, outside the source root: an abstract over String
	with one inline member, as `BlockContent` would be with an `isEmpty()`.
	A member makes it no plain abstract (PhpHaxeTypes.isPlainAbstract), so a
	record field and a parameter both refuse it, by the same rule; allowing
	inline-only members (wordpresshx-e3c.5) must admit it in both places.
**/
abstract Html(String) from String {
	public inline function isEmpty():Bool {
		return this.length == 0;
	}
}
