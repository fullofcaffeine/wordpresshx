final class Stamp {
	static var printed = 0;

	public function new() {}

	public function toString():String {
		printed++;
		return "stamp " + printed;
	}
}
