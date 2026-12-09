package recipe.cards;

import recipe.cards.editor.LatestRecipesEditor;
import recipe.cards.editor.RecipeEditor;
import recipe.cards.markup.LatestRecipesList;
import recipe.cards.markup.RecipeCard;
import recipe.cards.markup.SettingsIntro;
import wordpresshx.WordPress;

/**
	Recipe Cards, declared in Haxe. wphx derives the plugin header, the PHP
	that registers every hook, route, setting and block, the block's
	`block.json` and editor script, from this declaration, the methods it
	names, the settings class `CardSettings`, and the attributes classes
	`Recipe` and `LatestRecipes`. The blocks are `recipe-cards/recipe` and
	`recipe-cards/latest-recipes`: the plugin slug and the attributes class
	name. The second block's loader, `Kitchen.newest`, reads posts for its
	render function.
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
		],
		blocks: [
			Blocks.dynamicBlock(Recipe, {
				title: "Recipe card",
				category: Widgets,
				description: "A recipe card that the server renders from the dish, the cooking time and the vegetarian flag.",
				icon: "carrot",
				supports: {
					html: false
				},
				edit: RecipeEditor.edit,
				render: RecipeCard.render
			}),
			Blocks.dynamicBlock(LatestRecipes, {
				title: "Latest recipes",
				category: Widgets,
				description: "The newest published recipes, newest first.",
				icon: "list-view",
				supports: {
					html: false
				},
				edit: LatestRecipesEditor.edit,
				load: Kitchen.newest,
				render: LatestRecipesList.render
			})
		]
	});
}
