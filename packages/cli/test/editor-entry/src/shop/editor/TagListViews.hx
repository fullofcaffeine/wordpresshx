package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The tag list's views: its labels, separated by commas. */
final class TagListViews {
	public static function edit(props:EditProps<TagList>):BrowserNode {
		return <p {...BlockProps.edit({className: "tag-list"})}>{props.attributes.labels.join(", ")}</p>;
	}

	public static function save(props:SaveProps<TagList>):BrowserNode {
		return <p {...BlockProps.save({className: "tag-list"})}>{props.attributes.labels.join(", ")}</p>;
	}
}
