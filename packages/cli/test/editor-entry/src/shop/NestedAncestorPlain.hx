package shop;

import shop.editor.Bookmark;
import shop.editor.BookmarkViews;
import shop.editor.Note;
import shop.editor.NoteViews;
import wordpresshx.WordPress;

/** A block whose `ancestor` is a block that shows no inner blocks. **/
final class NestedAncestorPlain {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Bookmark, {
				title: "Bookmark",
				category: Text,
				ancestor: [Note],
				edit: BookmarkViews.edit,
				save: BookmarkViews.save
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
