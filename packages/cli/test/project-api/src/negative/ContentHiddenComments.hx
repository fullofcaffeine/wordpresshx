package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** WordPress shows comments of any published post in its feed and blocks. */
final class ContentHiddenComments {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {hiddenFromVisitors: true, supports: [Title, Comments]})]
	});
}
