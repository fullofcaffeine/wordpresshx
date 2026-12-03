package negative;

import wordpresshx.WordPress;

/** A sanitize callback receives only the submitted value; it cannot ask for another setting. */
final class SettingsSanitizeParameter {
	public static final definition = WordPress.plugin({
		settingsPages: [
			SettingsPage.options({
				slug: "hook-tracer",
				title: "Greeting",
				menuTitle: "Greeting",
				capability: ManageOptions,
				settings: [
					Setting.field("hook_tracer_greeting", "Greeting", cleanWith),
					Setting.field("hook_tracer_shout", "Shout", NegativeSettings.keepShout)
				]
			})
		]
	});

	public static function cleanWith(value:String, hook_tracer_shout:Bool):String {
		return hook_tracer_shout ? value.toUpperCase() : value;
	}
}
