package fixture.reads;

import wordpresshx.WordPress;

/** Positive tracer of the reads in `Board`: two post types and two taxonomies, one of them on core's posts. */
final class Site {
	public static final definition = WordPress.plugin({
		postTypes: [
			PostTypes.of(Task),
			PostTypes.of(Note, {name: "ht_note", hierarchical: true, supports: [Title, Thumbnail]})
		],
		taxonomies: [
			Taxonomies.of(Topic, {postTypes: [Task, Post]}),
			Taxonomies.of(Label, {name: "ht_label", postTypes: [Note]})
		]
	});
}
