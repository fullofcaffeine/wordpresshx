package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** `Template.block` outside a template. */
final class OutsideViews {
	public static function edit(props:EditProps<Rack>):BrowserNode {
		final first = Template.block(Paragraph);
		return <div {...InnerBlocksProps.edit(props, BlockProps.edit({}))} />;
	}

	public static function save(props:SaveProps<Rack>):BrowserNode {
		return <div {...InnerBlocksProps.save(props, BlockProps.save({}))} />;
	}
}
