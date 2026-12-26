package recipe.cards;

/**
	A recipe: a post type of its own, with a page for each recipe, an archive and
	a place in the admin menu. Its title is the dish and its content the steps.
	Each field is a custom field of the post, with its type and default. The
	editor's panel edits them, and the blocks, the routes and the title filter
	read them.
**/
@:structInit final class Recipe {
	@:label("Cooking time in minutes") public final minutes = 30;
	@:label("Servings") public final servings = 4;
	@:label("Vegetarian") public final vegetarian = false;
}
