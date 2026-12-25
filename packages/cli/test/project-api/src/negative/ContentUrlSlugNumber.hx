package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A number, which WordPress would read as a year. */
final class ContentUrlSlugNumber {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {urlSlug: "2026"})]
	});
}
