package typed.news.editor;

/** The note's one attribute; WordPress reads it back from the saved paragraph. */
final class NoteAttributes {
	@:wpSource(wordpress.hx.gutenberg.block.AttributeSource.Text)
	@:wpSelector(".typed-note__message")
	@:wpRole(wordpress.hx.gutenberg.block.AttributeRole.Content)
	@:wpDefault("")
	public final message:String;

	private function new(message:String) {
		this.message = message;
	}
}
