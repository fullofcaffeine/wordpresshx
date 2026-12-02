package negative;

import wordpresshx.WordPress;

final class SettingsUnknownType {
	public static final definition = WordPress.plugin({
		settingsPages: [
			SettingsPage.options({
				slug: "hook-tracer",
				title: "Counter",
				menuTitle: "Counter",
				capability: ManageOptions,
				settings: [Setting.field("hook_tracer_count", "Count", NegativeSettings.cleanCount)]
			})
		]
	});
}
