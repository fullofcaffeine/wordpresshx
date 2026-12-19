package typed.supports.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The label list shows its labels, separated by commas. */
final class LabelListViews {
	public static function edit(props:EditProps<LabelList>):BrowserNode {
		return <p {...BlockProps.edit({className: "label-list"})}>{props.attributes.labels.join(", ")}</p>;
	}

	public static function save(props:SaveProps<LabelList>):BrowserNode {
		return <p {...BlockProps.save({className: "label-list"})}>{props.attributes.labels.join(", ")}</p>;
	}
}
