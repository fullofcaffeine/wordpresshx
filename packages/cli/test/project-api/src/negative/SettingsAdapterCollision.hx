package negative;

import wordpresshx.WordPress;

final class SettingsAdapterCollision {
	public static final definition = WordPress.plugin({
		hooks: [Hook.action(Hooks.adminInit, Register_Settings)],
		settingsPages: [
			SettingsPage.options({
				slug: "hook-tracer",
				title: "Greeting",
				menuTitle: "Greeting",
				capability: ManageOptions,
				settings: [Setting.field("hook_tracer_greeting", "Greeting", NegativeSettings.cleanText)]
			})
		]
	});

	public static function Register_Settings():Void {}
}
