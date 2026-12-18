package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class TaxonomySlugTaken {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		taxonomies: [
			Taxonomies.of(negative.content.other.Task, {name: "ht_task_tag", postTypes: [Task]})
		]
	});
}
