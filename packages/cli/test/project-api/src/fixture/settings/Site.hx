package fixture.settings;

import wordpresshx.WordPress;

/**
	Positive tracer: two settings pages, a text setting and a checkbox, beside
	an admin_init hook; the first page has a server HXX intro. A filter, an
	action that takes only a setting, a markup-package filter, a route, and a
	render function take settings as parameters.
**/
final class Site {
	public static final definition = WordPress.plugin({
		hooks: [
			Hook.action(Hooks.adminInit, countAdminInit),
			Hook.filter(Hooks.theTitle, Greeting.sign),
			Hook.action(Hooks.adminMenu, Greeting.noteMenu),
			Hook.filter(Hooks.theTitle, fixture.markup.Card.title)
		],
		settingsPages: [
			SettingsPage.options({
				slug: "hook-tracer",
				title: "Greeting settings",
				menuTitle: "Greeting",
				capability: SettingsCapability.ManageOptions,
				settings: [
					Setting.field("hook_tracer_greeting", "Greeting text", Greeting.cleanText),
					Setting.field("hook_tracer_shout", "Shout it", Greeting.keepShout)
				],
				intro: fixture.markup.GreetingIntro.render
			}),
			SettingsPage.options({
				slug: "hook-tracer-advanced",
				title: "Advanced greeting",
				menuTitle: "Greeting (advanced)",
				capability: ManageOptions,
				settings: [Setting.field("hook_tracer_signature", "Signature", Greeting.cleanText)]
			})
		],
		routes: [
			Rest.get({
				namespace: "hook-tracer/v1",
				path: "/greeting/(?P<name>[a-z]+)",
				permission: Permission.Public,
				handler: Greeting.greet
			})
		]
	});

	static var adminInitCalls = 0;

	public static function countAdminInit():Void {
		adminInitCalls++;
	}
}
