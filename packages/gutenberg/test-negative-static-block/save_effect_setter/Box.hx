final class Box {
	public static var writes = 0;

	public var text(default, set):String = "";

	public function new() {}

	function set_text(value:String):String {
		writes++;
		return text = value;
	}
}
