package negative;

import wordpresshx.WordPress;

/** hook_tracer_shout is a checkbox, so the adapter passes a Bool. */
final class SettingsParameterBoolAsText {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get({
				namespace: "todo/v1",
				path: "/todos/(?P<id>\\d+)",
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

	public static function show(id:Int, hook_tracer_shout:String):NegativeTodo {
		return {id: id, title: hook_tracer_shout};
	}
}
