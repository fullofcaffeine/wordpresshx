package negative;

import fixture.settings.GreetingSettings;
import wordpresshx.WordPress;

/** An intro takes its page's settings class. */
final class SettingsIntroNone {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(GreetingSettings, {intro: fixture.markup.GreetingIntro.none})]
	});
}
