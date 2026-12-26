package recipe.cards;

/**
	The attributes of the latest recipes block: how many recipes it lists. The
	edit view changes it, the loader `BlockRecipes.newest` reads it, and
	`LatestRecipesList.render` takes it as one record.
**/
@:structInit final class LatestRecipes {
	public final count = 3;
}
