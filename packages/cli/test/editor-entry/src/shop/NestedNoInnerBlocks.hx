package shop;

import shop.editor.Note;
import shop.editor.NoteViews;
import wordpresshx.WordPress;

/** A block that sets `allowedBlocks` but whose edit view shows no inner blocks. **/
final class NestedNoInnerBlocks {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Note, {
				title: "Note",
				category: Text,
				allowedBlocks: [Paragraph],
				edit: NoteViews.edit,
				save: NoteViews.save
			})
		]
	});
}
