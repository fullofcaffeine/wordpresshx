package fixture.settings;

/** The first settings page: its slug is the plugin slug, and its title the plugin name. */
@:structInit final class GreetingSettings {
	@:label("Greeting text") public final greeting = "Hello";
	@:label("Shout it") public final shout = false;
}
