final class Leaky {
	public static var calls = 0;

	public function new() {}

	public function label():String {
		calls++;
		return "call " + calls;
	}
}
