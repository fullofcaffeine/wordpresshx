package negative;

import fixture.settings.GreetingSettings;
import wordpresshx.WordPress;

/** load gives the intro its data. */
final class IntroLoadWithoutIntro {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(GreetingSettings, {load: IntroLoadWithoutIntro.titles})]
	});

	public static function titles(settings:GreetingSettings):Array<String> {
		return [];
	}
}
