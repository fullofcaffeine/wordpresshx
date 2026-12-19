package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The deck shows and saves the blocks it holds. */
final class DeckViews {
	public static function edit(props:EditProps<Deck>):BrowserNode {
		return <div {...InnerBlocksProps.edit(props, BlockProps.edit({className: "deck"}))} />;
	}

	public static function save(props:SaveProps<Deck>):BrowserNode {
		return <div {...InnerBlocksProps.save(props, BlockProps.save({className: "deck"}))} />;
	}
}
