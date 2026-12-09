package negative;

import fixture.settings.GreetingSettings;
import wordpresshx.WordPress;

/** With a loader, the intro takes its result after the settings object. */
final class IntroLoadedMissing {
	public static final definition = WordPress.plugin({
		settings: [
			SettingsPage.of(GreetingSettings, {intro: fixture.markup.GreetingIntro.render, load: IntroLoadedMissing.titles})
		]
	});

	public static function titles(settings:GreetingSettings):Array<fixture.settings.Greeting.Signature> {
		return [];
	}
}
