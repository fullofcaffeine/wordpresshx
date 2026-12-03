package negative;

import wordpresshx.WordPress;

/** hook_tracer_greeting is a text field, so the adapter passes a String. */
final class SettingsParameterTextAsBool {
	public static final definition = WordPress.plugin({
		hooks: [Hook.filter(Hooks.theTitle, decorate)],
		settingsPages: [
			SettingsPage.options({
				slug: "hook-tracer",
				title: "Greeting",
				menuTitle: "Greeting",
				capability: ManageOptions,
				settings: [
					Setting.field("hook_tracer_greeting", "Greeting", NegativeSettings.cleanText),
					Setting.field("hook_tracer_shout", "Shout", NegativeSettings.keepShout)
				]
			})
		]
	});

	public static function decorate(title:String, hook_tracer_greeting:Bool):String {
		return title;
	}
}
