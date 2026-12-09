package negative;

import negative.settings.WidgetTitleSettings;
import wordpresshx.WordPress;

/** Plugin `widget`: every option starts with widget_, where WordPress keeps each widget's settings. */
final class SettingsCoreOptionWidget {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(WidgetTitleSettings)]
	});
}
