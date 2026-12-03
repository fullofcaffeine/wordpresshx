package negative;

import wordpresshx.WordPress;

final class SettingsSlugPrefix {
	public static final definition = WordPress.plugin({
		settingsPages: [
			SettingsPage.options({
				slug: "general",
				title: "Greeting",
				menuTitle: "Greeting",
				capability: ManageOptions,
				settings: [Setting.field("hook_tracer_greeting", "Greeting", NegativeSettings.cleanText)]
			})
		]
	});
}
