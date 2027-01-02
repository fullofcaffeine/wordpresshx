package task.panel;

import task.panel.editor.ChoreControls;
import task.panel.editor.DayViews;
import task.panel.markup.DayBadgeView;
import wordpresshx.WordPress;

/**
	A task board declared in Haxe: tasks with typed post meta, one value of
	which needs `manage_options`, reviews, whose two values need it too, and
	chores, whose effort needs it, each with a panel of the block editor's
	Document settings for its meta. The chore panel has controls of the
	plugin's own for three fields and hides one. A route plans a chore for a
	day and lists the chores of that day. Two blocks have an attribute of the
	same closed set as a chore's day.
**/
final class Site {
	public static final definition = WordPress.plugin({
		postTypes: [
			PostTypes.of(Task, {plural: "Tasks", auth: {estimate: ManageOptions}}),
			PostTypes.of(Review, {auth: {score: ManageOptions, votes: ManageOptions}}),
			PostTypes.of(Chore, {auth: {effort: ManageOptions}})
		],
		editor: [
			Editor.metaPanel(Task, {title: "Task details"}),
			Editor.metaPanel(Review),
			Editor.metaPanel(Chore, {
				title: "Chore details",
				controls: {
					room: ChoreControls.room,
					effort: ChoreControls.effort,
					archived: Hidden,
					backup: ChoreControls.backup
				}
			})
		],
		blocks: [
			Blocks.staticBlock(DayNote, {
				title: "Day note",
				category: Text,
				edit: DayViews.editNote,
				save: DayViews.saveNote
			}),
			Blocks.dynamicBlock(DayBadge, {
				title: "Day badge",
				category: Text,
				edit: DayViews.editBadge,
				render: DayBadgeView.render
			})
		],
		routes: [Rest.post("/chores/{id}", UserCan(EditPosts), Chores.plan)]
	});
}
