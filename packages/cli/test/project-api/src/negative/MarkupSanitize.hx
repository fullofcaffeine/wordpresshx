package negative;

import wordpresshx.WordPress;

final class MarkupSanitize {
	public static final definition = WordPress.plugin({
		settingsPages: [
			SettingsPage.options({
				slug: "hook-tracer",
				title: "Greeting",
				menuTitle: "Greeting",
				capability: ManageOptions,
				settings: [Setting.field("hook_tracer_greeting", "Greeting", fixture.markup.Badge.plain)]
			})
		]
	});
}
