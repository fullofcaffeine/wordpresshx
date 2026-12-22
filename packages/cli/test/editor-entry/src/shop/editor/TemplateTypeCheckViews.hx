package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** A template whose type check gives a book's String title the number that the JSON text holds. */
final class TemplateTypeCheckViews {
	public static function edit(props:EditProps<Shelf>):BrowserNode {
		return <ul {...InnerBlocksProps.edit(props, BlockProps.edit({}), {
			template: [Template.block(Book, {title: (haxe.Json.parse("5") : String)})]
		})} />;
	}

	public static function save(props:SaveProps<Shelf>):BrowserNode {
		return <ul {...InnerBlocksProps.save(props, BlockProps.save({}))} />;
	}
}
