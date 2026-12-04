package recipe.cards;

import recipe.cards.markup.SettingsIntro;
import wordpresshx.WordPress;

/**
	Recipe Cards, declared in Haxe. wphx derives the plugin header, the PHP
	that registers every hook, route and setting, and the block files from
	this declaration and the methods it names.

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
			})
		],
		settingsPages: [
			SettingsPage.options({
				slug: "recipe-cards",
				title: "Recipe cards",
				menuTitle: "Recipe cards",
				capability: SettingsCapability.ManageOptions,
				settings: [
					Setting.field("recipe_cards_footer", "Card footer", Kitchen.cleanFooter),
					Setting.field("recipe_cards_show_time", "Show cooking time", Kitchen.keepShowTime)
				],
				intro: SettingsIntro.render
			})
		]
	});
}
