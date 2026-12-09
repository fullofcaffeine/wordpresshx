package negative;

import fixture.editor.NoteViews;
import negative.blocks.Note;
import wordpresshx.WordPress;

/** The project core would put its blocks in WordPress's own namespace. */
final class BlocksDerivedNameCore {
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
