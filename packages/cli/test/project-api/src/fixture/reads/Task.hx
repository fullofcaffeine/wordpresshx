package fixture.reads;

/** A task: the post type `hook_tracer_task`, with a meta field of each type. */
@:structInit final class Task {
	public final due = "";
	public final done = false;
	@:key("task_estimate") public final estimate = 1;
}
