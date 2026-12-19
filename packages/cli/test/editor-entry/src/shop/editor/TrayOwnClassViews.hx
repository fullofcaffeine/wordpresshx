package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The tray's save view gives the element that holds its blocks a class that the block's own class contains. */
final class TrayOwnClassViews {
	public static function edit(props:EditProps<Tray>):BrowserNode {
		return <section {...BlockProps.edit({className: "box"})}>
			<div {...InnerBlocksProps.edit(props, {className: "tray"})} />
		</section>;
	}

	public static function save(props:SaveProps<Tray>):BrowserNode {
		return <section {...BlockProps.save({className: "box"})}>
			<div {...InnerBlocksProps.save(props, {className: "tray"})} />
		</section>;
	}
}
