package negative;

import negative.settings.NativeSettings;
import wordpresshx.WordPress;

/** The adapter names a settings class's PHP class after its Haxe path. */
final class SettingsNative {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(NativeSettings)]
	});
}
