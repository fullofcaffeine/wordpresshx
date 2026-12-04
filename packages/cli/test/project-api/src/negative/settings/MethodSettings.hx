package negative.settings;

@:structInit final class MethodSettings {
	public final greeting = "Hello";

	public function shouted():String {
		return greeting + "!";
	}
}
