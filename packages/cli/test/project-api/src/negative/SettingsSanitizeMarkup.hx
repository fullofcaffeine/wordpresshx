package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** A sanitize method returns the value to store, which only stock Haxe code does. */
final class SettingsSanitizeMarkup {
	public static final definition = WordPress.plugin({
		settings: [
			SettingsPage.of(GreetingSettings, {sanitize: {greeting: fixture.markup.Badge.plain}})
		]
	});
}
