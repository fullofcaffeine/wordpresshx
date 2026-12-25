package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A URL slug that WordPress uses itself. */
final class ContentUrlSlugReserved {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {urlSlug: "feed"})]
	});
}
