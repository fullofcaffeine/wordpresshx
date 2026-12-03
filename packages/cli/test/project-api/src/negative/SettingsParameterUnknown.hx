package negative;

import wordpresshx.WordPress;

/** A setting parameter must name a declared setting: here a typo of hook_tracer_greeting. */
final class SettingsParameterUnknown {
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

	public static function decorate(title:String, hook_tracer_greting:String):String {
		return title + hook_tracer_greting;
	}
}
