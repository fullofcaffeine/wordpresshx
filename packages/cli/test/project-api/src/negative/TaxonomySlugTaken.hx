package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A taxonomy class whose URL slug is the post type's. */
final class TaxonomySlugTaken {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		taxonomies: [
			Taxonomies.of(negative.content.other.Task, {name: "ht_task_tag", postTypes: [Task]})
		]
	});
}
