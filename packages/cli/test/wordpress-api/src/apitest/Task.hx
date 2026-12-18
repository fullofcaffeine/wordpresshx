package apitest;

/**
	A post type class: the post type `api_test_task` of the project
	`api-test`, with a meta field of each type and one whose default is true
	under a key of its own.
**/
@:structInit final class Task {
	public final due = "soon";
	public final done = false;
	public final estimate = 1;
	@:key("api_pinned") public final pinned = true;
}
