package negative;

import fixture.editor.NoteViews;
import negative.blocks.Note;
import wordpresshx.WordPress;

/** Gutenberg refuses capitals in a block name. */
final class BlocksNameInvalid {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Note, {
				name: "hook-tracer/Note",
				title: "Note",
				category: Text,
				edit: NoteViews.edit,
				save: NoteViews.save
			})
		]
	});
}
