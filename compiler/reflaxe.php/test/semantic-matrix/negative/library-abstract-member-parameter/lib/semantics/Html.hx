package semantics;

/** An inline conversion runs code, even though the other method is a simple query. **/
abstract Html(String) {
	@:to public inline function asText():String {
		return "[" + this + "]";
	}

	public inline function isEmpty():Bool {
		return this.length == 0;
	}
}
