package negative;

import wordpresshx.WordPress;

final class SettingsEmpty {
	public static final definition = WordPress.plugin({
		settingsPages: [
			SettingsPage.options({
				slug: "hook-tracer",
				title: "Greeting",
				menuTitle: "Greeting",
				capability: ManageOptions,
				settings: []
			})
		]
	});
}
