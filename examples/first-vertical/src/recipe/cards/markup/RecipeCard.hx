package recipe.cards.markup;

/**
	The front end of the recipe-cards/card block, rendered on the server. wphx
	compiles this package to PHP through reflaxe.php, so every value is
	escaped for the place it appears. WordPress calls `render` for each page
	view with the block's attributes, the recipe that `BlockRecipes.chosen`
	read, and the plugin's settings. Its text is in the site's language (`tr`
	and `trn`, with the plugin's slug as the text domain).
**/
final class RecipeCard {
	public static function render(card:Card, recipes:Array<RecipeFacts<ValidatedUrl>>, settings:CardSettings):ServerMarkup {
		if (recipes.length == 0) {
			return Markup.empty();
		}
		final recipe = recipes[0];
		return <article class="recipe-card">
			<h2 class="recipe-card__dish"><a href={recipe.link}>{recipe.dish}</a></h2>
			<if {recipe.courses.length > 0}><p class="recipe-card__courses">{recipe.courses}</p></if>
			<if {settings.showTime}><p class="recipe-card__time">{trn(recipe.minutes, 'Ready in ${recipe.minutes} minute', 'Ready in ${recipe.minutes} minutes')}</p></if>
			<p class="recipe-card__servings">{trn(recipe.servings, 'Serves ${recipe.servings} person', 'Serves ${recipe.servings} people')}</p>
			<if {recipe.vegetarian}><p class="recipe-card__tag">{tr("Vegetarian")}</p></if>
			<if {settings.footer.length > 0}><p class="recipe-card__footer">{settings.footer}</p></if>
		</article>;
	}
}
