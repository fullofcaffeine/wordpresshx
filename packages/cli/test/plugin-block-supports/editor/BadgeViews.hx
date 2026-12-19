package typed.supports.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The badge: the style an author chooses reaches its class through `BlockProps`. */
final class BadgeViews {
	public static function edit(props:EditProps<Badge>):BrowserNode {
		return <span {...BlockProps.edit({className: "badge"})}>{props.attributes.text}</span>;
	}

	public static function save(props:SaveProps<Badge>):BrowserNode {
		return <span {...BlockProps.save({className: "badge"})}>{props.attributes.text}</span>;
	}
}
