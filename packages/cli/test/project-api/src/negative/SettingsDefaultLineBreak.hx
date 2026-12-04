package negative;

import negative.settings.BrokenDefaultSettings;
import wordpresshx.WordPress;

/** A text default is printable ASCII: a line break cannot be typed into a text field and is outside the plan receipt. */
final class SettingsDefaultLineBreak {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(BrokenDefaultSettings)]
	});
}
