package fixture.settings;

import wordpresshx.WordPress;

/**
	Positive tracer: two settings pages, one per settings class, beside an
	admin_init hook; the first page has a server HXX intro and a sanitize
	method, and the second an intro that takes its loader's result. A
	filter, an action that takes only settings, a markup-package filter, a
	route, and a render function take settings classes as parameters.
**/
final class Site {
	public static final definition = WordPress.plugin({
		hooks: [
			Hook.action(Hooks.adminInit, countAdminInit),
			Hook.filter(Hooks.theTitle, Greeting.sign),
			Hook.action(Hooks.adminMenu, Greeting.noteMenu),
			Hook.filter(Hooks.theTitle, fixture.markup.Card.title)
		],
		settings: [
			SettingsPage.of(GreetingSettings, {
				sanitize: {greeting: Greeting.cleanText},
				intro: fixture.markup.GreetingIntro.render
			}),
			SettingsPage.of(AdvancedSettings, {
				title: "Advanced greeting",
				sanitize: {signature: Greeting.cleanText},
				intro: fixture.markup.GreetingIntro.signatures,
				load: Greeting.signatures
			})
		],
		routes: [Rest.get("/greeting/{name:[a-z]+}", Public, Greeting.greet)]
	});

	static var adminInitCalls = 0;

	public static function countAdminInit():Void {
		adminInitCalls++;
	}
}
