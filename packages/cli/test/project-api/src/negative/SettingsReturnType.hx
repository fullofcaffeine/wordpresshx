package negative;

import wordpresshx.WordPress;

final class SettingsReturnType {
	public static final definition = WordPress.plugin({
		settingsPages: [
			SettingsPage.options({
				slug: "hook-tracer",
				title: "Greeting",
				menuTitle: "Greeting",
				capability: ManageOptions,
				settings: [Setting.field("hook_tracer_long", "Long", NegativeSettings.isLong)]
			})
		]
	});
}
