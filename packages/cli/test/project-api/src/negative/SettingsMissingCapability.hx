package negative;

import wordpresshx.WordPress;

final class SettingsMissingCapability {
	public static final definition = WordPress.plugin({
		settingsPages: [
			SettingsPage.options({
				slug: "hook-tracer",
				title: "Greeting",
				menuTitle: "Greeting",
				settings: [Setting.field("hook_tracer_greeting", "Greeting", NegativeSettings.cleanText)]
			})
		]
	});
}
