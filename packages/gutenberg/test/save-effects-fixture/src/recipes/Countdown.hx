package recipes;

/** `for (step in new Countdown(3))` runs 3, 2, 1. */
final class Countdown {
	var left:Int;

	public function new(from:Int) {
		left = from;
	}

	public function hasNext():Bool {
		return left > 0;
	}

	public function next():Int {
		return left--;
	}
}
