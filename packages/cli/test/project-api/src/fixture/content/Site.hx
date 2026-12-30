package fixture.content;

import wordpresshx.WordPress;

/**
	Positive tracer: two post types. `Task` has four post meta fields of the
	three types and one of a closed set, one with a label, one with a meta key of its own and a
	negative default, three typed sanitize methods and a capability that
	writing one needs; its options name its plural, its editor features, its
	menu icon and its archive. `Note` has no fields, a name of its own, a
	singular name of its own, a URL slug of its own and a hierarchy. `Message` is hidden from visitors. Two taxonomies: `Topic`,
	hierarchical, with its plural, on `Task` and core's posts, and `Label`,
	flat, with a name of its own, on `Note`, and with the URL slug that `Message` does not use because it has no pages. Save callbacks: one after a task
	and a page is saved, one with the update flag, one after a REST save, one after every save of a task, one that takes nothing after every save of a core post, and one for every post type on the same action; a meta panel for `Task` (two controls of its own, the priority hidden).
**/
final class Site {
	public static final definition = WordPress.plugin({
		postTypes: [
			PostTypes.of(Task, {
				plural: "Tasks",
				supports: [Title, Editor, Author],
				hasArchive: true,
				menuIcon: "list-view",
				sanitize: {due: Tasks.cleanDue, estimate: Tasks.clampEstimate, state: Tasks.keepState},
				auth: {estimate: ManageOptions}
			}),
			PostTypes.of(Note, {
				name: "ht_note",
				urlSlug: "comment", // Only the registered name determines the REST save hook.
				singular: "Field note",
				hierarchical: true
			}),
			PostTypes.of(Message, {hiddenFromVisitors: true})
		],
		taxonomies: [
			Taxonomies.of(Topic, {plural: "Topics", postTypes: [Task, Post], hierarchical: true}),
			Taxonomies.of(Label, {name: "ht_label", urlSlug: "message", postTypes: [Note]})
		],
		hooks: [
			Hook.action(PostTypes.saved(Task), Tasks.onSave),
			Hook.action(PostTypes.saved(Page), Tasks.onSave),
			Hook.action(PostTypes.saved(Task), Tasks.noteSave),
			Hook.action(PostTypes.restSaved(Task), Tasks.onRestSave),
			Hook.action(PostTypes.afterSave(Task), Tasks.onAfterSave),
			Hook.action(PostTypes.afterSave(Post), Tasks.countPostSave),
			Hook.action(wordpresshx.CoreHooks.wpAfterInsertPost, Tasks.onAnySave)
		],
		editor: [
			Editor.metaPanel(Task, {
				title: "Task details",
				controls: {due: fixture.editor.TaskControls.due, done: fixture.editor.TaskControls.done, priority: Hidden}
			})
		]
	});
}
