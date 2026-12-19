package task.panel;

/** A task, the post type `task_panel_task`; each field is one of its post meta values and one control of its panel. */
@:structInit final class Task {
	@:label("Due date") public final due = "";
	public final done = false;
	public final estimate = 1;
}
