package differential;

final class Row {
	public static function show(name:String, depth:Int):String {
		return " " + depth + ":" + Cell.show(name, depth + 1);
	}
}
