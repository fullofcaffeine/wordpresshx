package recipe.cards.markup;

import wordpress.hx.hxx.ServerMarkup;

/**
	The intro of Settings > Recipe cards, which WordPress prints between the
	page heading and the settings form. It receives the saved value of each
	setting of the page, in the order the page lists them, named after the
	option.
**/
final class SettingsIntro {
	public static function render(recipe_cards_footer:String, recipe_cards_show_time:Bool):ServerMarkup {
		return <div class="recipe-cards-intro">
			<p>Card footer: <strong>{recipe_cards_footer}</strong></p>
			<p>Show cooking time: <strong><if {recipe_cards_show_time}>yes<else>no</if></strong></p>
		</div>;
	}
}
