package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentMenuIcon {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {menuIcon: "dashicons-list-view"})]
	});
}
