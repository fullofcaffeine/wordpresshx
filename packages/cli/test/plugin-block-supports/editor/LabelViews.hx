package typed.supports.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The label shows its text. */
final class LabelViews {
	public static function edit(props:EditProps<Label>):BrowserNode {
		return <span {...BlockProps.edit({className: "label"})}>{props.attributes.label}</span>;
	}

	public static function save(props:SaveProps<Label>):BrowserNode {
		return <span {...BlockProps.save({className: "label"})}>{props.attributes.label}</span>;
	}
}
