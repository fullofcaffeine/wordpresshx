package recipe.cards;

/**
	Settings > Recipe Cards. Each field is one WordPress option, stored as
	`recipe_cards_` and the field name in snake case, with the initializer as
	the value before the option is saved. The block's render function, the
	`/card` route and the settings page intro take this class as a
	parameter, and a test builds one as `{footer: "Fresh"}`.
**/
@:structInit final class CardSettings {
	/** The line under every card (`recipe_cards_footer`); `Kitchen.cleanFooter` keeps it short. */
	@:label("Card footer") public final footer = "Cooked with Recipe Cards";

	/** Whether cards show the cooking time (`recipe_cards_show_time`). */
	@:label("Show cooking time") public final showTime = true;
}
