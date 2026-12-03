package negative;

import wordpresshx.WordPress;

/**
	The first parameter of a the_title filter, which WordPress fills with the
	title, is named like the declared text setting hook_tracer_greeting. A
	parameter with the option prefix always receives the setting, so the
	filter would have no filtered value; it fails instead of swapping one
	String for the other.
**/
final class SettingsParameterFiltered {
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

	public static function decorate(hook_tracer_greeting:String):String {
		return hook_tracer_greeting;
	}
}
