package negative;

import fixture.editor.NoteViews;
import negative.blocks.Note;
import wordpresshx.WordPress;

/** A plugin's block cannot take a name in WordPress's own namespace. */
final class BlocksNameCore {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Note, {
				name: "core/note",
				title: "Note",
				category: Text,
				edit: NoteViews.edit,
				save: NoteViews.save
			})
		]
	});
}
