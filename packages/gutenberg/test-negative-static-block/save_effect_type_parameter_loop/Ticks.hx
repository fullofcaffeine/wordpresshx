final class Ticks {
	public static var issued = 0;

	var left:Int;

	public function new(count:Int) {
		left = count;
	}

	public function hasNext():Bool {
		return left > 0;
	}

	public function next():Int {
		left--;
		return ++issued;
	}
}
