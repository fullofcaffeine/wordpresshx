package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The book's edit view leaves its inner blocks to a helper (`BookParts.body`); its save view writes them itself. */
final class BookViews {
	public static function edit(props:EditProps<Book>):BrowserNode {
		return <li {...BlockProps.edit({className: "book"})}>
			<h3>{props.attributes.title}</h3>
			{BookParts.body(props)}
		</li>;
	}

	public static function save(props:SaveProps<Book>):BrowserNode {
		return <li {...BlockProps.save({className: "book"})}>
			<h3>{props.attributes.title}</h3>
			<div {...InnerBlocksProps.save(props, {className: "book__body"})} />
		</li>;
	}
}
