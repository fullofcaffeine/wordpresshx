package negative;

import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.WordPress;

final class SettingsIntroOutsidePackage {
	public static final definition = WordPress.plugin({
		settingsPages: [
			SettingsPage.options({
				slug: "hook-tracer",
				title: "Greeting",
				menuTitle: "Greeting",
				capability: ManageOptions,
				settings: [Setting.field("hook_tracer_greeting", "Greeting", NegativeSettings.cleanText)],
				intro: render
			})
		]
	});

	public static function render(hook_tracer_greeting:String):ServerMarkup {
		return fixture.markup.GreetingIntro.text(hook_tracer_greeting);
	}
}
