package recipe.cards.editor;

/**
	The recipe card's attributes: each initializer gives the type and the
	default. WordPress keeps them in the post's block comment, and
	`RecipeCard.render` takes them in this order, with these names and types.
**/
final class RecipeAttributes {
	public final dish = "Untitled dish";
	public final minutes = 30;
	public final vegetarian = false;
}
