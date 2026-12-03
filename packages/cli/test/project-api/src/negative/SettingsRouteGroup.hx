package negative;

import wordpresshx.WordPress;

/** A path group with the option prefix would collide with a setting parameter. */
final class SettingsRouteGroup {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get({
				namespace: "todo/v1",
				path: "/todos/(?P<hook_tracer_id>\\d+)",
				permission: Public,
				handler: show
			})
		],
		settingsPages: [
			SettingsPage.options({
				slug: "hook-tracer",
				title: "Greeting",
				menuTitle: "Greeting",
				capability: ManageOptions,
				settings: [
					Setting.field("hook_tracer_greeting", "Greeting", NegativeSettings.cleanText),
					Setting.field("hook_tracer_shout", "Shout", NegativeSettings.keepShout)
				]
			})
		]
	});

	public static function show(hook_tracer_id:Int):NegativeTodo {
		return {id: hook_tracer_id, title: "Todo"};
	}
}
