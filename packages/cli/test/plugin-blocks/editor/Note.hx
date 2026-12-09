package typed.news.editor;

/**
	The note block's one attribute; WordPress reads it back from the saved
	paragraph. A static block's attributes class may live in the editor
	package, because only the editor compile reads its fields; the block's
	name, typed-news/note, comes from the class name.
**/
final class Note {
	@:wpSource(wordpress.hx.gutenberg.block.AttributeSource.Text)
	@:wpSelector(".typed-note__message")
	@:wpRole(wordpress.hx.gutenberg.block.AttributeRole.Content)
	@:wpDefault("")
	public final message:String;

	private function new(message:String) {
		this.message = message;
	}
}
