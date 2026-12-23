package differential;

final class BadgeMaker {
	public static function next(label:String, count:Int):String {
		final badge = new Badge(label + count);
		return badge.text(count - 1);
	}
}
