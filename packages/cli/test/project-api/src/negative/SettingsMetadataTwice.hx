package negative;

import negative.settings.TwiceLabelSettings;
import wordpresshx.WordPress;

/** A setting has one label. */
final class SettingsMetadataTwice {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(TwiceLabelSettings)]
	});
}
