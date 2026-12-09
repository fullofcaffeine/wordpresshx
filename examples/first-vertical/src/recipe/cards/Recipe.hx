package recipe.cards;

/**
	The attributes of the recipe card block: each initializer gives the type
	and the default. WordPress keeps them in the post's block comment, the
	edit view changes them, and `RecipeCard.render` reads them as one record.
**/
@:structInit final class Recipe {
	public final dish = "Untitled dish";
	public final minutes = 30;
	public final vegetarian = false;
}
