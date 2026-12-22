package shop;

import shop.editor.Book;
import shop.editor.BookViews;
import shop.editor.Bookmark;
import shop.editor.BookmarkViews;
import shop.editor.Shelf;
import shop.editor.ShelfViews;
import shop.editor.TemplateTypeCheckViews;
import wordpresshx.WordPress;

/** A template that gives an attribute a value of another type behind a type check. **/
final class NestedTemplateTypeCheck {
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
				edit: TemplateTypeCheckViews.edit,
				save: TemplateTypeCheckViews.save
			})
		]
	});
}
