package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** A route would send a settings object as JSON to anyone it answers. */
final class SettingsResponseField {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/settings", Public, SettingsResponseField.show)],
		settings: [SettingsPage.of(GreetingSettings)]
	});

	public static function show(settings:GreetingSettings):SettingsReply {
		return {settings: settings};
	}
}

typedef SettingsReply = {
	final settings:GreetingSettings;
}
