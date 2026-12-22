package recipes;

/** A number of servings, written as text where it is joined to a string. */
final class Serving {
	final count:Int;

	public function new(count:Int) {
		this.count = count;
	}

	public function toString():String {
		return count == 1 ? "serves 1" : "serves " + count;
	}
}
