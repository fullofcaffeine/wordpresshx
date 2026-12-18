package shop.editor;

import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** A part of the book's edit view in another class: its props still tell which block holds the inner blocks. */
final class BookParts {
	public static function body(props:EditProps<Book>):BrowserNode {
		return <div {...InnerBlocksProps.edit(props, {className: "book__body"}, {templateLock: ContentOnly})} />;
	}
}
