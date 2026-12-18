package shop;

import shop.editor.Book;
import shop.editor.BookViews;
import shop.editor.Bookmark;
import shop.editor.BookmarkViews;
import shop.editor.Shelf;
import shop.editor.ShelfViews;
import wordpresshx.WordPress;

/** A block of this plugin named as another plugin's block. **/
final class NestedForeignOwn {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Book, {
				title: "Book",
				category: Text,
				parent: [ForeignBlock.named("shop/shelf")],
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
				allowedBlocks: [Book],
				edit: ShelfViews.edit,
				save: ShelfViews.save
			})
		]
	});
}
