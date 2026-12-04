package recipe.cards;

import recipe.cards.markup.SettingsIntro;
import wordpresshx.WordPress;

/**
	Recipe Cards, declared in Haxe. wphx derives the plugin header, the PHP
	that registers every hook, route and setting, and the block files from
	this declaration, the methods it names, and the settings class
	`CardSettings`.

	The block is declared in `editor/Editor.hx`, the browser entry.
**/
final class Site {
	public static final definition = WordPress.plugin({
		description: "Recipe cards for a food blog: a block rendered on the server, REST routes and a settings page, written in Haxe.",
		hooks: [
			Hook.action(Hooks.init, Kitchen.open),
			Hook.filter(Hooks.theTitle, Kitchen.labelRecipe)
		],
		routes: [
			Rest.get({
				namespace: "recipe-cards/v1",
				path: "/convert/(?P<grams>\\d+)",
				permission: Permission.Public,
				handler: Kitchen.convert
			}),
			Rest.get({
				namespace: "recipe-cards/v1",
				path: "/kitchen",
				permission: Permission.Capability("edit_posts"),
				handler: Kitchen.status
			}),
			Rest.get({
				namespace: "recipe-cards/v1",
				path: "/latest",
				permission: Permission.Public,
				handler: Kitchen.latest
			}),
			Rest.get({
				namespace: "recipe-cards/v1",
				path: "/drafts",
				permission: Permission.Capability("edit_posts"),
				handler: Kitchen.drafts
			}),
			Rest.get({
				namespace: "recipe-cards/v1",
				path: "/posts/(?P<id>\\d+)",
				permission: Permission.Public,
				handler: Kitchen.post
			}),
			Rest.get({
				namespace: "recipe-cards/v1",
				path: "/card",
				permission: Permission.Public,
				handler: Kitchen.card
			})
		],
		settings: [
			SettingsPage.of(CardSettings, {sanitize: {footer: Kitchen.cleanFooter}, intro: SettingsIntro.render})
		]
	});
}
