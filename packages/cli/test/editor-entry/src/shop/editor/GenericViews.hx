package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** Inner blocks in a helper that takes any block's props. */
final class GenericViews {
	public static function edit(props:EditProps<Rack>):BrowserNode {
		return body(props);
	}

	static function body<Attributes>(props:EditProps<Attributes>):BrowserNode {
		return <div {...InnerBlocksProps.edit(props, {className: "body"})} />;
	}

	public static function save(props:SaveProps<Rack>):BrowserNode {
		return <div {...InnerBlocksProps.save(props, BlockProps.save({}))} />;
	}
}
