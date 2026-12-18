package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** A dynamic block's edit view with inner blocks. */
final class CrateEditor {
	public static function edit(props:EditProps<shop.Crate>):BrowserNode {
		return <div {...InnerBlocksProps.edit(props, BlockProps.edit({}))} />;
	}
}
