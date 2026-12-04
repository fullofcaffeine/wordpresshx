package negative;

import negative.settings.GreetingSettings;

/**
	The private compile's view of a rewritten plan that names another settings
	class: the adapter would build an AdvancedSettings where the method takes
	GreetingSettings.
**/
final class PrivateSettingsClass {
	public static function note(settings:GreetingSettings):Void {
		Sys.println(settings.greeting);
	}
}
