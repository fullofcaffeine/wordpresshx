package negative;

import negative.settings.AccentSettings;
import wordpresshx.WordPress;

/** A text default is printable ASCII in the current profile. */
final class SettingsDefaultNonAscii {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(AccentSettings)]
	});
}
