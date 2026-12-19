package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.block.TemplateLock;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** A bin whose edit view keeps a paragraph with `templateLock: ContentOnly`, written as the enum's field. */
final class BinViews {
	public static function edit(props:EditProps<Bin>):BrowserNode {
		return <div {...InnerBlocksProps.edit(props, BlockProps.edit({className: "bin"}), {
			template: [Template.block(Paragraph)],
			templateLock: TemplateLock.ContentOnly
		})} />;
	}

	public static function save(props:SaveProps<Bin>):BrowserNode {
		return <div {...InnerBlocksProps.save(props, BlockProps.save({className: "bin"}))} />;
	}
}
