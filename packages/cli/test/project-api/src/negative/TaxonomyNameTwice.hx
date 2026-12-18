package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** A taxonomy with the name of a post type of the plugin. */
final class TaxonomyNameTwice {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Job, {name: "ht_job"})],
		taxonomies: [Taxonomies.of(Topic, {name: "ht_job", postTypes: [Job]})]
	});
}
