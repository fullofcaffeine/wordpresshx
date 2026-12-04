package negative;

import negative.settings.GreetingSettings;
import negative.settings.GenericSettings;
import wordpresshx.WordPress;

/** A settings class has no type parameters. */
final class SettingsTypeParameter {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(GenericSettings)]
	});
}
