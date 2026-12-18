package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A taxonomy of a plugin with a post type, attached to core's posts by string. */
final class TaxonomyPostTypeStringCore {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		taxonomies: [Taxonomies.of(Topic, {postTypes: ["post"]})]
	});
}
