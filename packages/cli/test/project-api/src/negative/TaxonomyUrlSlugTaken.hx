package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** The URL slug that a post type sets. */
final class TaxonomyUrlSlugTaken {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {urlSlug: "team-work"})],
		taxonomies: [Taxonomies.of(Topic, {urlSlug: "team-work", postTypes: [Task]})]
	});
}
