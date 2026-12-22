/** Overrides `text` in JavaScript under its native name, with a Haxe name of its own. */
class CountedLabel extends Label {
	static var saves = 0;

	@:keep @:native("text") function counted(message:String):String {
		saves++;
		return message + " " + saves;
	}
}
