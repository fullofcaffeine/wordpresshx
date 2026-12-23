package differential;

final class Cell {
	public static function show(name:String, depth:Int):String {
		if (name == "" || depth > 2) {
			return name.length + "";
		}
		return name + Outline.list([name + depth, ""], depth);
	}
}
