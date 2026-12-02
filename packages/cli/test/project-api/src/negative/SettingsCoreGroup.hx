package negative;

import wordpresshx.WordPress;

final class SettingsCoreGroup {
	public static final definition = WordPress.plugin({
		settingsPages: [
			SettingsPage.options({
				slug: "media",
				title: "Greeting",
				menuTitle: "Greeting",
				capability: ManageOptions,
				settings: [Setting.field("media_greeting", "Greeting", NegativeSettings.cleanText)]
			})
		]
	});
}
