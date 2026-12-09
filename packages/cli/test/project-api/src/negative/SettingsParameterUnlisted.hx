package negative;

import negative.settings.GreetingSettings;
import negative.settings.AdvancedSettings;
import wordpresshx.WordPress;

/** A callback receives only settings classes the plugin lists. */
final class SettingsParameterUnlisted {
	public static final definition = WordPress.plugin({
		hooks: [Hook.filter(Hooks.theTitle, decorate)],
		settings: [SettingsPage.of(GreetingSettings)]
	});

	public static function decorate(title:String, settings:AdvancedSettings):String {
		return title + settings.signature;
	}
}
