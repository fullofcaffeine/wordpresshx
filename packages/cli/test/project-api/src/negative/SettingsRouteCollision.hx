package negative;

import negative.settings.GreetingSettings;
import wordpresshx.WordPress;

/** A route handler named like the generated page method. */
final class SettingsRouteCollision {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get({
				namespace: "hook-tracer/v1",
				path: "/greeting",
				permission: Permission.Public,
				handler: SettingsRouteCollision.render_hook_tracer
			})
		],
		settings: [SettingsPage.of(GreetingSettings)]
	});

	public static function render_hook_tracer():Reply {
		return {text: "x"};
	}
}

typedef Reply = {
	final text:String;
}
