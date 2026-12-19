package task.panel;

import wordpresshx.WordPress;

/**
	A task board declared in Haxe: tasks with typed post meta, one value of
	which needs `manage_options`, and reviews, whose one value needs it too,
	each with a panel of the block editor's Document settings for its meta.
**/
final class Site {
	public static final definition = WordPress.plugin({
		postTypes: [
			PostTypes.of(Task, {plural: "Tasks", auth: {estimate: ManageOptions}}),
			PostTypes.of(Review, {auth: {score: ManageOptions}})
		],
		editor: [
			Editor.metaPanel(Task, {title: "Task details"}),
			Editor.metaPanel(Review, {title: "Review"})
		]
	});
}
