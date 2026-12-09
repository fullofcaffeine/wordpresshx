package recipe.cards.markup;

import recipe.cards.CardSettings;
import recipe.cards.Recipe;
import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.I18n.tr;
import wordpresshx.I18n.trn;

/**
	The front end of the recipe-cards/recipe block, rendered on the server.
	wphx compiles this package to PHP through reflaxe.php, so every value is
	escaped for the place it appears. WordPress calls `render` for each page
	view with the block's attributes as one `Recipe`, and then the plugin's
	settings. Its text is in the site's language (`tr` and `trn`, with the
	plugin's slug as the text domain).
**/
final class RecipeCard {
	public static function render(recipe:Recipe, settings:CardSettings):ServerMarkup {
		return <article class="recipe-card" data-dish={recipe.dish}>
			<h3 class="recipe-card__dish">{recipe.dish}</h3>
			<if {settings.showTime}><p class="recipe-card__time">{trn(recipe.minutes, 'Ready in ${recipe.minutes} minute', 'Ready in ${recipe.minutes} minutes')}</p></if>
			<if {recipe.vegetarian}><p class="recipe-card__tag">{tr("Vegetarian", {comment: "a tag on a recipe card"})}</p></if>
			<if {settings.footer.length > 0}><p class="recipe-card__footer">{settings.footer}</p></if>
		</article>;
	}
}
