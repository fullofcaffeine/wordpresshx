package differential;

/**
	HTML that a library rendered, declared outside the source root. Like a
	downstream library's trusted-HTML type, it offers an inline query but
	no conversion from or to `String`. Only `Brand.html` makes one.
**/
abstract Html(String) {
	public inline function isEmpty():Bool {
		return this == "";
	}

	public inline function size():Int {
		return this.length;
	}
}
