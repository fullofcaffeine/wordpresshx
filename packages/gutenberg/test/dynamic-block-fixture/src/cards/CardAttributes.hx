package cards;

/** A dynamic block's attributes: stored in its block comment, each with a default. */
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
