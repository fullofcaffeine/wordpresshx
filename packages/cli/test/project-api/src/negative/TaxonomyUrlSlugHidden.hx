package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A taxonomy only of hidden post types has no pages either. */
final class TaxonomyUrlSlugHidden {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {hiddenFromVisitors: true})],
		taxonomies: [Taxonomies.of(Topic, {urlSlug: "front-desk-topics", postTypes: [Task]})]
	});
}
