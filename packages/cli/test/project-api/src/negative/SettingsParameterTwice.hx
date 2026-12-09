package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** A callback takes each settings class once. */
final class SettingsParameterTwice {
	public static final definition = WordPress.plugin({
		hooks: [Hook.filter(Hooks.theTitle, decorate)],
		settings: [SettingsPage.of(GreetingSettings)]
	});

	public static function decorate(title:String, first:GreetingSettings, second:GreetingSettings):String {
		return title + first.greeting + second.greeting;
	}
}
