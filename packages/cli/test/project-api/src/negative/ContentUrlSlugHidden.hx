package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A hidden type has no pages, so it has no URL. */
final class ContentUrlSlugHidden {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {hiddenFromVisitors: true, urlSlug: "front-desk-tasks"})]
	});
}
