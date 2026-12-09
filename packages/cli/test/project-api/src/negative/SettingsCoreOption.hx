package negative;

import negative.settings.FrontSettings;
import wordpresshx.WordPress;

/** Plugin `page`: the field onFront would store WordPress's own page_on_front. */
final class SettingsCoreOption {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(FrontSettings)]
	});
}
