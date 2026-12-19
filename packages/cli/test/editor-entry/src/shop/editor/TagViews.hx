package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The tag's views. */
final class TagViews {
	public static function edit(props:EditProps<Tag>):BrowserNode {
		return <span {...BlockProps.edit({className: "tag"})}>{props.attributes.label}</span>;
	}

	public static function save(props:SaveProps<Tag>):BrowserNode {
		return <span {...BlockProps.save({className: "tag"})}>{props.attributes.label}</span>;
	}
}
