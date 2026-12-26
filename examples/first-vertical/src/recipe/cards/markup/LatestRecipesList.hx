package recipe.cards.markup;

/**
	The front end of the recipe-cards/latest-recipes block. WordPress calls
	`render` for each page view with the block's attributes, the recipes that
	its loader, `BlockRecipes.newest`, read, and the plugin's settings. Each
	name is untrusted text, which server HXX escapes as text.
**/
final class LatestRecipesList {
	public static function render(block:LatestRecipes, recipes:Array<RecipeFacts<ValidatedUrl>>, settings:CardSettings):ServerMarkup {
		return <section class="latest-recipes">
			<h2 class="latest-recipes__title">{tr("Latest recipes")}</h2>
			<if {recipes.length == 0}>
				<p class="latest-recipes__empty">{tr("No recipes yet.")}</p>
			<else>
				<ul class="latest-recipes__list"><for {recipe in recipes}><li class="latest-recipes__item"><a href={recipe.link}>{recipe.dish}</a><if {settings.showTime}> <span class="latest-recipes__time">{tr('${recipe.minutes} min')}</span></if></li></for></ul>
			</if>
		</section>;
	}
}
