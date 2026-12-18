package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** Options in a variable. */
final class OptionsVariableViews {
	public static function edit(props:EditProps<Rack>):BrowserNode {
		final options = {orientation: wordpress.hx.gutenberg.block.Orientation.Horizontal};
		return <div {...InnerBlocksProps.edit(props, BlockProps.edit({}), options)} />;
	}

	public static function save(props:SaveProps<Rack>):BrowserNode {
		return <div {...InnerBlocksProps.save(props, BlockProps.save({}))} />;
	}
}
