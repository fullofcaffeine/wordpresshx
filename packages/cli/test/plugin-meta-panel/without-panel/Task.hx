package task.plain;

/** A task, the post type `task_plain_task`; each field is one of its post meta values. */
@:structInit final class Task {
	@:label("Due date") public final due = "";
	public final done = false;
	public final estimate = 1;
}
