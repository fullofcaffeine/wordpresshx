package shop.editor;

/** The note's attribute, read back from the saved paragraph. */
final class Note {
	@:wpSource(wordpress.hx.gutenberg.block.AttributeSource.Text)
	@:wpSelector("p")
	@:wpDefault("")
	public final text:String;

	private function new(text:String) {
		this.text = text;
	}
}
