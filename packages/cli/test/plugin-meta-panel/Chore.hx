package task.panel;

/**
	A chore, the post type `task_panel_chore`, whose panel shows the room and
	the effort in controls of the plugin's own (`editor/ChoreControls.hx`),
	the urgent flag in the panel's toggle, and hides `archived`. Writing the
	effort needs `manage_options`.
**/
@:structInit final class Chore {
	public final room = "";
	public final effort = 1;
	public final urgent = false;
	public final archived = false;
}
