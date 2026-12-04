package negative;

import wordpresshx.WordPress;

/** options.php checks manage_options when it saves any settings page. */
final class SettingsCapabilityNotManageOptions {
	public static final definition = WordPress.plugin({
		settingsPages: [
			SettingsPage.options({
				slug: "hook-tracer",
				title: "Greeting",
				menuTitle: "Greeting",
				capability: Capability.EditPosts,
				settings: [Setting.field("hook_tracer_greeting", "Greeting", NegativeSettings.cleanText)]
			})
		]
	});
}
