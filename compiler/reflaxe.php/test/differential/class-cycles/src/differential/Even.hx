package differential;

final class Even {
	public static function holds(count:Int):Bool {
		return count <= 0 ? count == 0 : Odd.holds(count - 1);
	}
}
