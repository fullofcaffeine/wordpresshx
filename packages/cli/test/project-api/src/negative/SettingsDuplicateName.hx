package negative;

import wordpresshx.WordPress;

final class SettingsDuplicateName {
	public static final definition = WordPress.plugin({
		settingsPages: [
			SettingsPage.options({
				slug: "hook-tracer",
				title: "Greeting",
				menuTitle: "Greeting",
				capability: ManageOptions,
				settings: [Setting.field("hook_tracer_greeting", "Greeting", NegativeSettings.cleanText)]
			}),
			SettingsPage.options({
				slug: "hook-tracer-more",
				title: "More",
				menuTitle: "More",
				capability: ManageOptions,
				settings: [
					Setting.field("hook_tracer_greeting", "Greeting again", NegativeSettings.cleanText)
				]
			})
		]
	});
}
