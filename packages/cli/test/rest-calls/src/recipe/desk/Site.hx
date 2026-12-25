package recipe.desk;

import recipe.desk.editor.*;
import wordpresshx.WordPress;

/** A plugin whose block calls the plugin's own routes. */
final class Site {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/recipes/{id}", UserCan(EditPosts), Recipes.find),
			Rest.post("/recipes/{id}", UserCan(EditPosts), Recipes.rename),
			Rest.get("/notes/{name}", Public, Recipes.note),
			// Nobody has this capability.
			Rest.get("/secret", UserCan(Capability.custom("open_recipe_safe")), Recipes.secret),
			Rest.get("/newest", Public, Recipes.newest),
			Rest.get("/latest", Public, Recipes.newest)
		],
		blocks: [
			Blocks.staticBlock(RecipeLink, {
				title: "Recipe link",
				category: Widgets,
				edit: RecipeLinkViews.edit,
				save: RecipeLinkViews.save,
				viewScript: RecipeLinkViews.start
			})
		]
	});
}
