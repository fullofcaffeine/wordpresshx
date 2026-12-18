package shop;

import shop.editor.Book;
import shop.editor.BookViews;
import shop.editor.Bookmark;
import shop.editor.BookmarkViews;
import shop.editor.Rack;
import shop.editor.Shelf;
import shop.editor.ShelfViews;
import shop.editor.TemplateBookViews;
import wordpresshx.WordPress;

/** A template that puts a block where its `parent` does not let it be. **/
final class NestedTemplateParent {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Book, {
				title: "Book",
				category: Text,
				parent: [Shelf],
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
			}),
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				edit: TemplateBookViews.edit,
				save: TemplateBookViews.save
			})
		]
	});
}
