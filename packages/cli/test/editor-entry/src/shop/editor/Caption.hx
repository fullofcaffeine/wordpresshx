package shop.editor;

/** A caption whose text is rich text, which a transform does not take yet. */
final class Caption {
	@:wpSource(wordpress.hx.gutenberg.block.AttributeSource.RichText)
	@:wpSelector("p")
	@:wpDefault("")
	public final text:String;

	private function new(text:String) {
		this.text = text;
	}
}
