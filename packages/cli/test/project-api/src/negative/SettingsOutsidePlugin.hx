package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** A settings page is listed in WordPress.plugin. */
final class SettingsOutsidePlugin {
	public static final page = SettingsPage.of(GreetingSettings);
}
