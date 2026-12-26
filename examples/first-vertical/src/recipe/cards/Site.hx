package recipe.cards;

import recipe.cards.editor.*;
import recipe.cards.markup.*;
import wordpresshx.CoreHooks;
import wordpresshx.WordPress;

/**
	Recipe Cards, declared in Haxe. wphx derives the plugin header, the PHP
	that registers everything below, each block's `block.json` and the editor
	scripts from this declaration and the classes and methods it names. The
	names that WordPress stores come from the plugin slug and the class names:
	the post type `recipe_cards_recipe`, the taxonomy `recipe_cards_course`,
	and the blocks `recipe-cards/card`, `recipe-cards/latest-recipes` and
	`recipe-cards/ingredient`.
**/
final class Site {
	public static final definition = WordPress.plugin({
		description: "Recipes for a food blog: a page for each recipe, and cards and lists of them in any post. Written in Haxe.",
		postTypes: [
			PostTypes.of(Recipe, {
				urlSlug: "recipes",
				hasArchive: true,
				menuIcon: "carrot",
				supports: [Title, Editor, Excerpt, Thumbnail],
				sanitize: {minutes: Kitchen.atLeastOne, servings: Kitchen.atLeastOne}
			})
		],
		taxonomies: [
			Taxonomies.of(Course, {postTypes: [Recipe], urlSlug: "courses", hierarchical: true})
		],
		hooks: [
			Hook.filter(Hooks.theTitle, Kitchen.labelRecipe),
			Hook.filter(CoreHooks.enterTitleHere, Kitchen.askForDish)
		],
		routes: [
			Rest.get("/convert/{grams}", Public, Kitchen.convert),
			Rest.get("/recipes", Public, Kitchen.recipes),
			Rest.get("/recipes/{id}", Public, Kitchen.recipe),
			Rest.patch("/recipes/{id}", UserCan(EditPosts), Kitchen.correct)
		],
		settings: [
			SettingsPage.of(CardSettings, {
				sanitize: {footer: Kitchen.cleanFooter},
				intro: SettingsIntro.render
			})
		],
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Recipe card",
				category: Widgets,
				description: "One of your recipes: its name with a link, its cooking time, servings and courses.",
				icon: "carrot",
				supports: {
					html: false
				},
				edit: CardEditor.edit,
				load: BlockRecipes.chosen,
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
				load: BlockRecipes.newest,
				render: LatestRecipesList.render
			}),
			Blocks.staticBlock(Ingredient, {
				title: "Ingredient",
				category: Text,
				description: "A line of a recipe's ingredients, in grams and in ounces.",
				icon: "food",
				supports: {
					html: false
				},
				edit: IngredientViews.edit,
				save: IngredientViews.save
			})
		],
		editor: [Editor.metaPanel(Recipe, {title: "Recipe details"})]
	});
}
