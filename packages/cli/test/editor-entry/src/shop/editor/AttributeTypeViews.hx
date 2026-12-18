package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** A template that gives a book's title a number. */
final class AttributeTypeViews {
	public static function edit(props:EditProps<Shelf>):BrowserNode {
		return <ul {...InnerBlocksProps.edit(props, BlockProps.edit({}), {
			template: [Template.block(Book, {title: 3})]
		})} />;
	}

	public static function save(props:SaveProps<Shelf>):BrowserNode {
		return <ul {...InnerBlocksProps.save(props, BlockProps.save({}))} />;
	}
}
