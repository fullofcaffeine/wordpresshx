package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** An archive is a page, and a hidden type has none. */
final class ContentHiddenArchive {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {hiddenFromVisitors: true, hasArchive: true})]
	});
}
