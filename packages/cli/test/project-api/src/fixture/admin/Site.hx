package fixture.admin;

import fixture.markup.ReviewState;
import fixture.markup.TaskPage;
import wordpresshx.WordPress;

/**
	Positive tracer: two admin pages. The first has a title, a loader that
	takes a settings class, and two actions: one that takes a settings class
	after a form class with a field of each type, and one that takes only its
	form class and needs a capability of its own. The second has a custom capability and no title, and its body
	takes a settings class.
**/
final class Site {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(ReviewSettings)],
		postTypes: [PostTypes.of(Task)],
		adminPages: [
			AdminPage.of(TaskPage.render, {
				title: "Review tasks",
				capability: EditOthersPosts,
				load: Tasks.open,
				actions: [Tasks.reschedule, {run: Tasks.archive, capability: ManageOptions}]
			}),
			AdminPage.of(ReviewState.render, {capability: Capability.custom("manage_reviews")})
		]
	});
}
