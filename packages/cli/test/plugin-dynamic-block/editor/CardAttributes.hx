package typed.cards.editor;

/**
	The card's attributes. A dynamic block saves no HTML, so WordPress keeps
	them in the block comment; the server render function takes them in this
	order, with these names and types.
**/
final class CardAttributes {
	@:wpDefault("Untitled")
	public final title:String;

	@:wpDefault(3)
	public final count:Int;

	@:wpDefault(false)
	public final highlighted:Bool;

	private function new(title:String, count:Int, highlighted:Bool) {
		this.title = title;
		this.count = count;
		this.highlighted = highlighted;
	}
}
