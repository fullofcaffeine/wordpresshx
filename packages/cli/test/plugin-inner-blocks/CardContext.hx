package nested.cards;

/** A shelf inside a card can read the card's title. A shelf on its own gets the empty string. */
@:structInit final class CardContext {
	@:key("nested-cards/title") public final title = "";
}
