package negative;

import fixture.settings.GreetingSettings;
import fixture.settings.AdvancedSettings;
import wordpresshx.WordPress;

/** An intro's loader takes nothing, or the page's settings class. */
final class IntroLoaderOtherClass {
	public static final definition = WordPress.plugin({
		settings: [
			SettingsPage.of(GreetingSettings, {intro: fixture.markup.GreetingIntro.titled, load: IntroLoaderOtherClass.titles})
		]
	});

	public static function titles(settings:AdvancedSettings):Array<String> {
		return [];
	}
}
