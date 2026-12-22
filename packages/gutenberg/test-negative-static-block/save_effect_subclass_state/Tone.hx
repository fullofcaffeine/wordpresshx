/** No fields of its own; a subclass has one that changes. */
class Tone {
	public function new() {}

	public function label():String {
		return "plain";
	}

	public function bump():Void {}
}
