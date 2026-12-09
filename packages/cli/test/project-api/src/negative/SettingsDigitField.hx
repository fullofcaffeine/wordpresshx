package negative;

import negative.settings.GreetingSettings;
import negative.settings.DigitSettings;
import wordpresshx.WordPress;

/** A settings field name uses letters only. */
final class SettingsDigitField {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(DigitSettings)]
	});
}
