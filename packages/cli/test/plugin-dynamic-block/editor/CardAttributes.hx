package typed.cards.editor;

/**
	The card's attributes: each initializer gives the type and the default.
	A dynamic block saves no HTML, so WordPress keeps them in the block
	comment; the server render function takes them in this order, with these
	names and types.
**/
final class CardAttributes {
	public final title = "Untitled";
	public final count = 3;
	public final highlighted = false;
}
