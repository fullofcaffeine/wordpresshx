package recipes;

/** A cooking time: adding two adds the minutes, and the text is hours and minutes. */
abstract Minutes(Int) from Int {
	@:op(A + B) static function add(left:Minutes, right:Minutes):Minutes {
		return left.total() + right.total();
	}

	public inline function total():Int {
		return this;
	}

	@:to public function toText():String {
		final hours = Std.int(this / 60);
		final rest = this % 60;
		return hours == 0 ? rest + " min" : rest == 0 ? hours + " h" : hours
			+ " h "
			+ StringTools.lpad(Std.string(rest), "0", 2)
			+ " min";
	}
}
