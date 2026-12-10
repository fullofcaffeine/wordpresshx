package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** A later page's slug comes from its class name, and a page slug has no `_`. */
final class SettingsSlugCharacter {
	public static final definition = WordPress.plugin({
		settings: [
			SettingsPage.of(GreetingSettings),
			SettingsPage.of(negative.settings.Extra_Settings, {title: "Extra"})
		]
	});
}
