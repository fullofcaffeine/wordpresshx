package negative;

import wordpresshx.WordPress;

final class SettingsMarkupLabel {
	public static final definition = WordPress.plugin({
		settingsPages: [
			SettingsPage.options({
				slug: "hook-tracer",
				title: "Greeting",
				menuTitle: "Greeting",
				capability: ManageOptions,
				settings: [
					Setting.field("hook_tracer_greeting", "<b>Greeting</b>", NegativeSettings.cleanText)
				]
			})
		]
	});
}
