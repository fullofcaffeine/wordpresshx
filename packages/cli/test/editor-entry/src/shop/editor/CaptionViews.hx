package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The caption's views. */
final class CaptionViews {
	public static function edit(props:EditProps<Caption>):BrowserNode {
		return <p {...BlockProps.edit({className: "caption"})} />;
	}

	public static function save(props:SaveProps<Caption>):BrowserNode {
		return <p {...BlockProps.save({className: "caption"})} />;
	}
}
