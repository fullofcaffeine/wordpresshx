package negative;

import fixture.settings.GreetingSettings;
import wordpresshx.WordPress;

/** The page always passes its settings object. */
final class SettingsIntroOptional {
	public static final definition = WordPress.plugin({
		settings: [
			SettingsPage.of(GreetingSettings, {intro: fixture.markup.GreetingIntro.optional})
		]
	});
}
