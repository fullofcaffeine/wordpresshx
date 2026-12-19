package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** A tray whose edit view keeps a template of one paragraph with `templateLock: All`, as `LockedDeckViews` does. */
final class LockedTrayViews {
	public static function edit(props:EditProps<Tray>):BrowserNode {
		return <div {...InnerBlocksProps.edit(props, BlockProps.edit({className: "tray"}), {
			template: [Template.block(Paragraph)],
			templateLock: All
		})} />;
	}

	public static function save(props:SaveProps<Tray>):BrowserNode {
		return <div {...InnerBlocksProps.save(props, BlockProps.save({className: "tray"}))} />;
	}
}
