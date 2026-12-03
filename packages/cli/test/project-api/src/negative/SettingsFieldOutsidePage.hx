package negative;

import wordpresshx.WordPress;

final class SettingsFieldOutsidePage {
	public static final definition = WordPress.plugin();
	static final orphan = Setting.field("hook_tracer_greeting", "Greeting", NegativeSettings.cleanText);
}
