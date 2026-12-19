package shop;

import shop.editor.Bookmark;
import shop.editor.BookmarkViews;
import wordpresshx.WordPress;

/** A layout on a block that holds no blocks. **/
final class SupportsLayoutNoInner {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Bookmark, {
				title: "Bookmark",
				category: Text,
				supports: {layout: true},
				edit: BookmarkViews.edit,
				save: BookmarkViews.save
			})
		]
	});
}
