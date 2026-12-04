package negative.settings;

@:structInit final class ConstructorSettings {
	public final greeting:String;

	public function new(greeting:String) {
		this.greeting = greeting.toUpperCase();
	}
}
