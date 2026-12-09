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
			Rest.get("/convert/{grams}", Public, Kitchen.convert),
			Rest.get("/kitchen", UserCan(EditPosts), Kitchen.status),
			Rest.get("/latest", Public, Kitchen.latest),
			Rest.get("/drafts", UserCan(EditPosts), Kitchen.drafts),
			Rest.get("/posts/{id}", Public, Kitchen.post),
			Rest.get("/card", Public, Kitchen.card)
		],
		settings: [
			SettingsPage.of(CardSettings, {
				sanitize: {footer: Kitchen.cleanFooter},
				intro: SettingsIntro.render
			})
		]
	});
}
