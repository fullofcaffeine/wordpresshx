package typed.supports.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The row holds its blocks in its own element, which the flex layout lays out; it starts with two paragraphs. */
final class RowViews {
	public static function edit(props:EditProps<Row>):BrowserNode {
		return <div {...InnerBlocksProps.edit(props, BlockProps.edit({className: "row"}), {
			template: [Template.block(Paragraph), Template.block(Paragraph)]
		})} />;
	}

	public static function save(props:SaveProps<Row>):BrowserNode {
		return <div {...InnerBlocksProps.save(props, BlockProps.save({className: "row"}))} />;
	}
}
