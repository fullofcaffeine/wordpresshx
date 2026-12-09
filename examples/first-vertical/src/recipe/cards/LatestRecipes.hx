package recipe.cards;

/**
	The attributes of the latest recipes block: how many posts it lists. The
	edit view changes it, the loader `Kitchen.newest` reads it, and
	`LatestRecipesList.render` takes it as one record.
**/
@:structInit final class LatestRecipes {
	public final count = 3;
}
