package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** Two classes of one name in two packages give one page slug. */
final class SettingsSlugCollision {
	public static final definition = WordPress.plugin({
		settings: [
			SettingsPage.of(GreetingSettings),
			SettingsPage.of(negative.settings.AdvancedSettings, {title: "Advanced"}),
			SettingsPage.of(negative.other.AdvancedSettings, {title: "Other"})
		]
	});
}
