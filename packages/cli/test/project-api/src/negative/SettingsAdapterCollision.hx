package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** A hook callback named like a generated settings method. */
final class SettingsAdapterCollision {
	public static final definition = WordPress.plugin({
		hooks: [Hook.action(Hooks.init, Register_Settings)],
		settings: [SettingsPage.of(GreetingSettings)]
	});

	public static function Register_Settings():Void {}
}
