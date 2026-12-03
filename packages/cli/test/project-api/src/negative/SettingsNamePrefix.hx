package negative;

import wordpresshx.WordPress;

final class SettingsNamePrefix {
	public static final definition = WordPress.plugin({
		settingsPages: [
			SettingsPage.options({
				slug: "hook-tracer",
				title: "Site title",
				menuTitle: "Site title",
				capability: ManageOptions,
				settings: [Setting.field("blogname", "Site title", NegativeSettings.cleanText)]
			})
		]
	});
}
