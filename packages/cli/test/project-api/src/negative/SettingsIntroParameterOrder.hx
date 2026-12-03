package negative;

import wordpresshx.WordPress;

final class SettingsIntroParameterOrder {
	public static final definition = WordPress.plugin({
		settingsPages: [
			SettingsPage.options({
				slug: "hook-tracer",
				title: "Greeting",
				menuTitle: "Greeting",
				capability: ManageOptions,
				settings: [
					Setting.field("hook_tracer_greeting", "Greeting", NegativeSettings.cleanText),
					Setting.field("hook_tracer_shout", "Shout it", NegativeSettings.keepShout)
				],
				intro: fixture.markup.GreetingIntro.reversed
			})
		]
	});
}
