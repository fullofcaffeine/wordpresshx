package negative;

import wordpresshx.WordPress;

final class SettingsIntroParameterType {
	public static final definition = WordPress.plugin({
		settingsPages: [
			SettingsPage.options({
				slug: "hook-tracer",
				title: "Greeting",
				menuTitle: "Greeting",
				capability: ManageOptions,
				settings: [Setting.field("hook_tracer_greeting", "Greeting", NegativeSettings.cleanText)],
				intro: fixture.markup.GreetingIntro.shout
			})
		]
	});
}
