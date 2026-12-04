package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** A settings object cannot stand in for the filtered value. */
final class SettingsParameterFiltered {
	public static final definition = WordPress.plugin({
		hooks: [Hook.filter(Hooks.theTitle, decorate)],
		settings: [SettingsPage.of(GreetingSettings)]
	});

	public static function decorate(settings:GreetingSettings):String {
		return settings.greeting;
	}
}
