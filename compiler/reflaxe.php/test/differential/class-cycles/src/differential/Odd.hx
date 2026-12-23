package differential;

final class Odd {
	public static function holds(count:Int):Bool {
		return count <= 0 ? false : Even.holds(count - 1);
	}
}
