package shop;

import shop.editor.Book;
import shop.editor.BookViews;
import shop.editor.Bookmark;
import shop.editor.BookmarkViews;
import shop.editor.Shelf;
import shop.editor.ShelfViews;
import wordpresshx.WordPress;

/** A shelf whose empty `allowedBlocks` would keep out the books of its template: their `parent` does not name it. **/
final class NestedTemplateEmptyAllowed {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Book, {
				title: "Book",
				category: Text,
				edit: BookViews.edit,
				save: BookViews.save
			}),
			Blocks.staticBlock(Bookmark, {
				title: "Bookmark",
				category: Text,
				ancestor: [Shelf],
				edit: BookmarkViews.edit,
				save: BookmarkViews.save
			}),
			Blocks.staticBlock(Shelf, {
				title: "Shelf",
				category: Design,
				allowedBlocks: [],
				edit: ShelfViews.edit,
				save: ShelfViews.save
			})
		]
	});
}
