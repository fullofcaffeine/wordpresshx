package negative;

import fixture.settings.GreetingSettings;
import wordpresshx.WordPress;

/** An intro takes its own page's settings class. */
final class SettingsIntroOtherClass {
	public static final definition = WordPress.plugin({
		settings: [
			SettingsPage.of(GreetingSettings, {intro: fixture.markup.GreetingIntro.advanced})
		]
	});
}
