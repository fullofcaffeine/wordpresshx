package negative;

import fixture.settings.GreetingSettings;
import wordpresshx.WordPress;
import wordpress.hx.hxx.ServerMarkup;

/** Only the markup package compiles server HXX. */
final class SettingsIntroOutsidePackage {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(GreetingSettings, {intro: render})]
	});

	public static function render(settings:GreetingSettings):ServerMarkup {
		return null;
	}
}
