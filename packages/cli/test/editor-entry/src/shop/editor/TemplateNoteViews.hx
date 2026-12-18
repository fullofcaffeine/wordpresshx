package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The shelf's template puts a note on it, which its `allowedBlocks` leaves out. */
final class TemplateNoteViews {
	public static function edit(props:EditProps<Shelf>):BrowserNode {
		return <ul {...InnerBlocksProps.edit(props, BlockProps.edit({}), {
			template: [Template.block(Book), Template.block(Note)]
		})} />;
	}

	public static function save(props:SaveProps<Shelf>):BrowserNode {
		return <ul {...InnerBlocksProps.save(props, BlockProps.save({}))} />;
	}
}
