package negative;

import wordpresshx.WordPress;

final class SettingsRouteCollision {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get({
				namespace: "todo/v1",
				path: "/todos/(?P<id>\\d+)",
				permission: Permission.Public,
				handler: SettingsRouteCollision.render_hook_tracer
			})
		],
		settingsPages: [
			SettingsPage.options({
				slug: "hook-tracer",
				title: "Greeting",
				menuTitle: "Greeting",
				capability: ManageOptions,
				settings: [Setting.field("hook_tracer_greeting", "Greeting", NegativeSettings.cleanText)]
			})
		]
	});

	public static function render_hook_tracer(id:Int):NegativeTodo {
		return {id: id, title: "Todo"};
	}
}
