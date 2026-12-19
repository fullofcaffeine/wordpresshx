package typed.supports.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The box: its spacing comes from the block supports, through `BlockProps`. */
final class BoxViews {
	public static function edit(props:EditProps<Box>):BrowserNode {
		return <p {...BlockProps.edit({className: "box"})}>{props.attributes.text}</p>;
	}

	public static function save(props:SaveProps<Box>):BrowserNode {
		return <p {...BlockProps.save({className: "box"})}>{props.attributes.text}</p>;
	}
}
