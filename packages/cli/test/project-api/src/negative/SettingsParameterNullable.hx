package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** The adapter always passes the settings. */
final class SettingsParameterNullable {
	public static final definition = WordPress.plugin({
		hooks: [Hook.filter(Hooks.theTitle, decorate)],
		settings: [SettingsPage.of(GreetingSettings)]
	});

	public static function decorate(title:String, settings:Null<GreetingSettings>):String {
		return title;
	}
}
