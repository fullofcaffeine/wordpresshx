package recipe.cards.markup;

import wordpress.hx.hxx.ServerMarkup;

/**
	The front end of the recipe-cards/recipe block, rendered on the server.
	wphx compiles this package to PHP through reflaxe.php, so every value is
	escaped for the place it appears. WordPress calls `render` for each page
	view with the block's attributes, in the order `RecipeAttributes` declares
	them.
**/
final class RecipeCard {
	public static function render(dish:String, minutes:Int, vegetarian:Bool):ServerMarkup {
		return <article class="recipe-card" data-dish={dish}>
			<h3 class="recipe-card__dish">{dish}</h3>
			<p class="recipe-card__time">Ready in {minutes} minutes</p>
			<if {vegetarian}><p class="recipe-card__tag">Vegetarian</p></if>
		</article>;
	}
}
