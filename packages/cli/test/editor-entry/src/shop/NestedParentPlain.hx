package shop;

import shop.editor.Book;
import shop.editor.BookViews;
import shop.editor.Note;
import shop.editor.NoteViews;
import wordpresshx.WordPress;

/** A block whose `parent` is a block that shows no inner blocks. **/
final class NestedParentPlain {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Book, {
				title: "Book",
				category: Text,
				parent: [Note],
				edit: BookViews.edit,
				save: BookViews.save
			}),
			Blocks.staticBlock(Note, {
				title: "Note",
				category: Text,
				edit: NoteViews.edit,
				save: NoteViews.save
			})
		]
	});
}
