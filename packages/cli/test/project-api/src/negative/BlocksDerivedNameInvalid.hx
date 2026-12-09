package negative;

import fixture.editor.NoteViews;
import negative.blocks.Note;
import wordpresshx.WordPress;

/** The project 2fa-tools cannot be a block namespace, which starts with a letter. */
final class BlocksDerivedNameInvalid {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Note, {
				title: "Note",
				category: Text,
				edit: NoteViews.edit,
				save: NoteViews.save
			})
		]
	});
}
