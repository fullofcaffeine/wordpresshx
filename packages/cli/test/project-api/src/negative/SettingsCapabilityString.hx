package negative;

import wordpresshx.WordPress;

final class SettingsCapabilityString {
	public static final definition = WordPress.plugin({
		settingsPages: [
			SettingsPage.options({
				slug: "hook-tracer",
				title: "Greeting",
				menuTitle: "Greeting",
				capability: "read",
				settings: [Setting.field("hook_tracer_greeting", "Greeting", NegativeSettings.cleanText)]
			})
		]
	});
}
