package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** A dynamic block's edit view without inner blocks. */
final class CratePlainEditor {
	public static function edit(props:EditProps<shop.Crate>):BrowserNode {
		return <div {...BlockProps.edit({})}>{props.attributes.label}</div>;
	}
}
