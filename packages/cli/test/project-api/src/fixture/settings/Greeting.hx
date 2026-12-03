package fixture.settings;

final class Greeting {
	public static function cleanText(value:String):String {
		return StringTools.trim(value);
	}

	public static function keepShout(value:Bool):Bool {
		return value;
	}
}
