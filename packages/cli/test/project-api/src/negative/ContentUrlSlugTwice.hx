package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A URL slug that the class of another post type gives. */
final class ContentUrlSlugTwice {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task), PostTypes.of(Job, {urlSlug: "task"})]
	});
}
