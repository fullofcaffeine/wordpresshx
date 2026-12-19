package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The tray's save view writes its blocks in an element without a class. */
final class TrayBareViews {
	public static function edit(props:EditProps<Tray>):BrowserNode {
		return <section {...BlockProps.edit({className: "tray"})}>
			<div {...InnerBlocksProps.edit(props, {className: "tray__items"})} />
		</section>;
	}

	public static function save(props:SaveProps<Tray>):BrowserNode {
		return <section {...BlockProps.save({className: "tray"})}>
			<div {...InnerBlocksProps.save(props, {})} />
		</section>;
	}
}
