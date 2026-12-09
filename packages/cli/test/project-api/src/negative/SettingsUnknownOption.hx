package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** A misspelled option is refused, not ignored. */
final class SettingsUnknownOption {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(GreetingSettings, {intros: fixture.markup.GreetingIntro.render})]
	});
}
