package negative;

import negative.settings.ChildrenSettings;
import wordpresshx.WordPress;

/** Plugin `category`: the field children would store category_children, the category hierarchy WordPress keeps. */
final class SettingsCoreOptionChildren {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(ChildrenSettings)]
	});
}
