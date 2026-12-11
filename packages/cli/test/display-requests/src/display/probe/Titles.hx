package display.probe;

final class Titles {
	public static function bracket(title:String):String {
		return "[" + title + "]";
	}

	public static function notePaid(orderId:Int):Void {}

	public static function show(id:Int):Shown {
		return {id: id};
	}

	public static function cleanSuffix(value:String):String {
		return StringTools.trim(value);
	}

	public static function activate(networkWide:Bool):Void {}
}

typedef Shown = {
	final id:Int;
}
