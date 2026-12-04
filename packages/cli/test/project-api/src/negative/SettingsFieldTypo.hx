package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** A misspelled field is Haxe's own error, positioned where it is read. */
final class SettingsFieldTypo {
	public static final definition = WordPress.plugin({
		hooks: [Hook.filter(Hooks.theTitle, decorate)],
		settings: [SettingsPage.of(GreetingSettings)]
	});

	public static function decorate(title:String, settings:GreetingSettings):String {
		return title + settings.greting;
	}
}
