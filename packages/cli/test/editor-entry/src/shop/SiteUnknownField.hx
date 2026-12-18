package shop;

import shop.editor.NoteViews;
import shop.editor.Note;
import wordpresshx.WordPress;

/** block.json metadata fields are the Gutenberg block builder's; an unknown one is refused where it is written. */
final class SiteUnknownField {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Note, {
				title: "Note",
				category: Text,
				editorStyle: "file:./editor.css",
				edit: NoteViews.edit,
				save: NoteViews.save
			})
		]
	});
}
