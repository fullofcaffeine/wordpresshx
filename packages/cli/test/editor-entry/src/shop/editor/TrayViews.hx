package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The tray holds its blocks in an element inside it, which has a class of its own. */
final class TrayViews {
	public static function edit(props:EditProps<Tray>):BrowserNode {
		return <section {...BlockProps.edit({className: "tray"})}>
			<h2>{props.attributes.label}</h2>
			<div {...InnerBlocksProps.edit(props, {className: "tray__items"})} />
		</section>;
	}

	public static function save(props:SaveProps<Tray>):BrowserNode {
		return <section {...BlockProps.save({className: "tray"})}>
			<h2>{props.attributes.label}</h2>
			<div {...InnerBlocksProps.save(props, {className: "tray__items"})} />
		</section>;
	}
}
