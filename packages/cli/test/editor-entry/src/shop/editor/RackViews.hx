package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.CoreBlock;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;
// Imported last, as sorted imports put it: Gutenberg's `Template` must still be the one `Template.block` names.
import wordpresshx.WordPress;

/** The rack starts with a heading and a paragraph, and lifts any lock of a block around it. */
final class RackViews {
	public static function edit(props:EditProps<Rack>):BrowserNode {
		return <div {...InnerBlocksProps.edit(props, BlockProps.edit({className: "rack"}), {
			template: [Template.block(CoreBlock.Heading), Template.block(Paragraph)],
			templateLock: Unlocked
		})} />;
	}

	public static function save(props:SaveProps<Rack>):BrowserNode {
		return <div {...InnerBlocksProps.save(props, BlockProps.save({className: "rack"}))} />;
	}
}
