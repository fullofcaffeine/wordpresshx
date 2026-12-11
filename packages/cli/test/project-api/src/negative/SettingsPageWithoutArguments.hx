package negative;

import wordpresshx.WordPress;

final class SettingsPageWithoutArguments {
	public static final definition = WordPress.plugin({settings: [SettingsPage.of()]});
}
