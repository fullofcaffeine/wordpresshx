package negative;

import wordpresshx.WordPress;

/** The contract's second argument has the name of a setting, so a callback that copies it would read the option instead. */
final class DeclaredSettingNamedArgument {
	public static final badge:FilterHook<(label:String, hook_tracer_greeting:String) -> String> = Hook.declareFilter("hook_tracer_badge");

	public static final definition = WordPress.plugin({
		hooks: [Hook.filter(badge, decorate)],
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

	public static function decorate(label:String, hook_tracer_greeting:String):String {
		return label + hook_tracer_greeting;
	}
}
