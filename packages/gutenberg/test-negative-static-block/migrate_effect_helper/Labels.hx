final class Labels {
	public static var issued = 0;

	public static function next(text:String):String {
		issued++;
		return text == "" ? "NOTE" : "NOTE " + issued;
	}
}
