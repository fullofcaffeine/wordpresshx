package negative;

import negative.settings.GreetingSettings;
import negative.settings.AdvancedSettings;
import wordpresshx.WordPress;

/** The editor entry names render as the render function of hook-tracer/card (the test passes it as wordpress-hx-block-renders); after the block's attribute it takes a settings class the plugin does not list. */
final class SettingsRenderUnlisted {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(GreetingSettings)]
	});

	public static function render(title:String, settings:AdvancedSettings):String {
		return title + settings.signature;
	}
}
