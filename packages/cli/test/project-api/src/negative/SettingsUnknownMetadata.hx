package negative;

import negative.settings.GreetingSettings;
import negative.settings.LabelTypoSettings;
import wordpresshx.WordPress;

/** An unknown metadata entry on a settings field is refused, not ignored. */
final class SettingsUnknownMetadata {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(LabelTypoSettings)]
	});
}
