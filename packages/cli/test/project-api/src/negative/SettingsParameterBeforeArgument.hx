package negative;

import wordpresshx.WordPress;

/** Setting parameters come after the hook arguments. */
final class SettingsParameterBeforeArgument {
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

	public static function decorate(hook_tracer_greeting:String, title:String):String {
		return title;
	}
}
