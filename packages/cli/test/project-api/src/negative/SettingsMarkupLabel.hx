package negative;

import negative.settings.GreetingSettings;
import negative.settings.MarkupLabelSettings;
import wordpresshx.WordPress;

/** WordPress prints labels as HTML. */
final class SettingsMarkupLabel {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(MarkupLabelSettings)]
	});
}
