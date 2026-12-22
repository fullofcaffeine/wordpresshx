package checks;

/** Writes through `@:arrayAccess` on an array the caller made. */
abstract Words(Array<String>) from Array<String> {
	@:arrayAccess function set(index:Int, value:String):String {
		this[index] = value;
		return value;
	}

	@:arrayAccess function get(index:Int):String {
		return this[index];
	}
}
