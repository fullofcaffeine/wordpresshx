package typed.cards;

/**
	The card block's attributes: each initializer gives the type and the
	default. A dynamic block saves no HTML of its own, so WordPress keeps them in the
	block comment; the editor changes them and the server render function
	takes them as one record, so the class lives beside Site, outside the
	editor and markup packages. The block's name, typed-cards/card, comes
	from the class name.
**/
@:structInit final class Card {
	public final title = "Untitled";
	public final count = 3;
	public final highlighted = false;
}
