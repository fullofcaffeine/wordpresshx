package negative;

import negative.settings.RolesSettings;
import wordpresshx.WordPress;

/** Plugin `wp`: @:option names wp_user_roles, where WordPress stores the roles of a site with the default table prefix. */
final class SettingsCoreOptionNamed {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(RolesSettings)]
	});
}
