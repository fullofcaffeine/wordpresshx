package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** WordPress values come first, then settings classes. */
final class SettingsParameterBeforeArgument {
	public static final definition = WordPress.plugin({
		hooks: [Hook.action(Hooks.adminMenu, noteMenu)],
		settings: [SettingsPage.of(GreetingSettings)]
	});

	public static function noteMenu(settings:GreetingSettings, context:String):Void {}
}
