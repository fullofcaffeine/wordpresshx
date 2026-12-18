package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A taxonomy attached to a post type by string. */
final class TaxonomyPostTypeString {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		taxonomies: [Taxonomies.of(Topic, {postTypes: ["hook_tracer_task"]})]
	});
}
