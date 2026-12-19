package task.plain;

import wordpresshx.WordPress;

/** The same task post type, with its post meta and an `auth` capability, and no meta panel: server code only. */
final class Site {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {plural: "Tasks", auth: {estimate: ManageOptions}})]
	});
}
