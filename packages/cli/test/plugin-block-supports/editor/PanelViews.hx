package typed.supports.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The panel holds the blocks that its variation starts it with. */
final class PanelViews {
	public static function edit(props:EditProps<Panel>):BrowserNode {
		return <div {...InnerBlocksProps.edit(props, BlockProps.edit({className: "panel"}))} />;
	}

	public static function save(props:SaveProps<Panel>):BrowserNode {
		return <div {...InnerBlocksProps.save(props, BlockProps.save({className: "panel"}))} />;
	}
}
