package nested.cards.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** A badge shows its label. */
final class BadgeViews {
	public static function edit(props:EditProps<Badge>):BrowserNode {
		return <span {...BlockProps.edit({className: "badge"})}>{props.attributes.label}</span>;
	}

	public static function save(props:SaveProps<Badge>):BrowserNode {
		return <span {...BlockProps.save({className: "badge"})}>{props.attributes.label}</span>;
	}
}
