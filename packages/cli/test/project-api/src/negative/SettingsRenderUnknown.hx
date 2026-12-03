package negative;

import wordpresshx.WordPress;

/**
	The editor entry names render as the render function of hook-tracer/card
	(the test passes it as wordpress-hx-block-renders). After the block's
	attribute, a parameter with the option prefix must name a declared
	setting. In a real build the function is in the markup package; the stock
	compile reads only its signature either way.
**/
final class SettingsRenderUnknown {
	public static final definition = WordPress.plugin({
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

	public static function render(title:String, hook_tracer_footer:String):String {
		return title + hook_tracer_footer;
	}
}
