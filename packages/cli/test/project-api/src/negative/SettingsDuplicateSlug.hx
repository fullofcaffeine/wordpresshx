package negative;

import wordpresshx.WordPress;

final class SettingsDuplicateSlug {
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
				slug: "hook-tracer",
				title: "Signature",
				menuTitle: "Signature",
				capability: ManageOptions,
				settings: [Setting.field("hook_tracer_signature", "Signature", NegativeSettings.cleanText)]
			})
		]
	});
}
