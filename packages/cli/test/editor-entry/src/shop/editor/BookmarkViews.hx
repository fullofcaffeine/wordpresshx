package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The bookmark's views. */
final class BookmarkViews {
	public static function edit(props:EditProps<Bookmark>):BrowserNode {
		return <span {...BlockProps.edit({className: "bookmark"})}>Page</span>;
	}

	public static function save(props:SaveProps<Bookmark>):BrowserNode {
		return <span {...BlockProps.save({className: "bookmark"})}>Page</span>;
	}
}
