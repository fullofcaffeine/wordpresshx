package shop;

import shop.editor.Book;
import shop.editor.BookViews;
import shop.editor.Note;
import shop.editor.NoteViews;
import shop.editor.Shelf;
import shop.editor.TemplateNoteViews;
import wordpresshx.WordPress;

/** A template that puts a block where `allowedBlocks` leaves it out. **/
final class NestedTemplateAllowed {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Book, {
				title: "Book",
				category: Text,
				parent: [Shelf],
				edit: BookViews.edit,
				save: BookViews.save
			}),
			Blocks.staticBlock(Note, {
				title: "Note",
				category: Text,
				edit: NoteViews.edit,
				save: NoteViews.save
			}),
			Blocks.staticBlock(Shelf, {
				title: "Shelf",
				category: Design,
				allowedBlocks: [Book],
				edit: TemplateNoteViews.edit,
				save: TemplateNoteViews.save
			})
		]
	});
}
