package negative;

import fixture.editor.NoteViews;
import negative.blocks.Note;
import wordpresshx.WordPress;

/** Two blocks of one attributes class get the same derived name. */
final class BlocksDuplicateName {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Note, {
				title: "Note",
				category: Text,
				edit: NoteViews.edit,
				save: NoteViews.save
			}),
			Blocks.staticBlock(Note, {
				title: "Other note",
				category: Text,
				edit: NoteViews.edit,
				save: NoteViews.save
			})
		]
	});
}
