package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A URL slug that the class cannot show is refused, as for `name`. */
final class ContentUrlSlugNotLiteral {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {urlSlug: "front-" + "desk"})]
	});
}
