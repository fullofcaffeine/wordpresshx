package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** A settings class in the markup package is compiled by reflaxe.php only. */
final class SettingsInMarkup {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(fixture.markup.MarkupSettings)]
	});
}
