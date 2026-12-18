package fixture.content;

import wordpresshx.WordPress;

/**
	Positive tracer: two post types. `Task` has four post meta fields of the
	three types, one with a label, one with a meta key of its own and a
	negative default, two typed sanitize methods and a capability that
	writing one needs; its options name its plural, its editor features, its
	menu icon and its archive. `Note` has no fields, a name of its own, a
	singular name of its own and a hierarchy.
**/
final class Site {
	public static final definition = WordPress.plugin({
		postTypes: [
			PostTypes.of(Task, {
				plural: "Tasks",
				supports: [Title, Editor, Author],
				hasArchive: true,
				menuIcon: "list-view",
				sanitize: {due: Tasks.cleanDue, estimate: Tasks.clampEstimate},
				auth: {estimate: ManageOptions}
			}),
			PostTypes.of(Note, {name: "ht_note", singular: "Field note", hierarchical: true})
		]
	});
}
