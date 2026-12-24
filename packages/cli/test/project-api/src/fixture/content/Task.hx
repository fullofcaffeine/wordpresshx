package fixture.content;

/** A task: the post type `hook_tracer_task`, whose fields are its post meta. */
@:structInit final class Task {
	@:label("Due date") public final due = "";
	public final done = false;
	public final estimate = 1;
	@:key("task_priority") public final priority = -2;
	public final state = State.InReview;
}
