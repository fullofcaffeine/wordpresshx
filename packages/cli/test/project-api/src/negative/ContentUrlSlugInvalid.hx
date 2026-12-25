package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A URL slug with a capital and a space. */
final class ContentUrlSlugInvalid {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {urlSlug: "Front Desk"})]
	});
}
