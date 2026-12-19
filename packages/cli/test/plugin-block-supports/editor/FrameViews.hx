package typed.supports.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The frame holds blocks, as the panel it was made from does. */
final class FrameViews {
	public static function edit(props:EditProps<Frame>):BrowserNode {
		return <div {...InnerBlocksProps.edit(props, BlockProps.edit({className: "frame"}))} />;
	}

	public static function save(props:SaveProps<Frame>):BrowserNode {
		return <div {...InnerBlocksProps.save(props, BlockProps.save({className: "frame"}))} />;
	}
}
