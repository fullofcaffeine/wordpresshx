package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

final class KeepDataNotLiteral {
	static inline final KEEP = true;

	public static final definition = WordPress.plugin({settings: [SettingsPage.of(GreetingSettings)], keepDataOnUninstall: KEEP});
}
