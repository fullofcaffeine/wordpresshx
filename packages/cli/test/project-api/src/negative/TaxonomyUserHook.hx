package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class TaxonomyUserHook {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {hiddenFromVisitors: true})],
		taxonomies: [Taxonomies.of(Topic, {name: "user", postTypes: [Task, Post]})]
	});
}
