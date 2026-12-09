package fixture.lifecycle;

/** The plugin's lifecycle callbacks. */
final class Setup {
	static var activations = 0;
	static var welcome = "";

	public static function activate(networkWide:Bool, settings:SetupSettings):Void {
		activations += networkWide ? 2 : 1;
		welcome = settings.welcome;
	}

	public static function clearCache():Void {
		welcome = "";
	}

	public static function cleanup():Void {
		activations = 0;
	}
}
