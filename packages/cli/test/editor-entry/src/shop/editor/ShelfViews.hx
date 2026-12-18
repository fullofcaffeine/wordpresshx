package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The shelf holds two books when it is inserted, the second with a bookmark and a paragraph inside. */
final class ShelfViews {
	public static function edit(props:EditProps<Shelf>):BrowserNode {
		return <ul {...InnerBlocksProps.edit(props, BlockProps.edit({className: "shelf"}), {
			template: [
				Template.block(Book, {title: "First"}),
				Template.block(Book, {title: "Second", pages: 250}, [Template.block(Bookmark, {page: 12}), Template.block(Paragraph)])
			],
			templateLock: Insert,
			orientation: Horizontal
		})} />;
	}

	public static function save(props:SaveProps<Shelf>):BrowserNode {
		return <ul {...InnerBlocksProps.save(props, BlockProps.save({className: "shelf"}))} />;
	}
}
