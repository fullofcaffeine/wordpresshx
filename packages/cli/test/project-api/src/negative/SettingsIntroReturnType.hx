package negative;

import fixture.settings.GreetingSettings;
import wordpresshx.WordPress;

/** The page prints the intro without escaping it again. */
final class SettingsIntroReturnType {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(GreetingSettings, {intro: fixture.markup.GreetingIntro.plain})]
	});
}
