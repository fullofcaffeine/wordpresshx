package shop.editor;

import wordpress.hx.gutenberg.block.BlockElementProps;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The tray's save view passes props that the compiler cannot read in the call. */
final class TrayUnreadViews {
	public static function edit(props:EditProps<Tray>):BrowserNode {
		return <section {...BlockProps.edit({className: "box"})}>
			<div {...InnerBlocksProps.edit(props, {className: "tray__items"})} />
		</section>;
	}

	public static function save(props:SaveProps<Tray>):BrowserNode {
		final items:BlockElementProps = {className: "tray__items"};
		return <section {...BlockProps.save({className: "box"})}>
			<div {...InnerBlocksProps.save(props, items)} />
		</section>;
	}
}
