import wordpress.hx.gutenberg.block.Block;
import wordpress.hx.gutenberg.block.BlockCategory;

final class Attributes {
	@:native("duration")
	public final minutes:Int = 5;
}

class Main {
	public static function main():Void {
		Block.define(Attributes, {
			name: "wordpresshx/callout",
			title: "Callout",
			category: BlockCategory.Text,
			assets: {editorScript: "callout-editor", style: "callout-style", script: "wordpress-blocks-handle"}
		});
		Block.define(sdk060.fixture.BookGridAttributes, {
			name: "wordpresshx/book-grid",
			title: "Book grid",
			category: BlockCategory.Widgets,
			assets: {editorScript: "book-grid-editor", render: "book-grid-render"}
		});
	}
}
