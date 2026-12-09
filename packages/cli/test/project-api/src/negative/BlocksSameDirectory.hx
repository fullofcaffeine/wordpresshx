package negative;

import fixture.editor.NoteViews;
import negative.blocks.Note;
import wordpresshx.WordPress;

/** Two names that differ only in the namespace would share one block directory. */
final class BlocksSameDirectory {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Note, {
				title: "Note",
				category: Text,
				edit: NoteViews.edit,
				save: NoteViews.save
			}),
			Blocks.staticBlock(Note, {
				name: "other-plugin/note",
				title: "Note",
				category: Text,
				edit: NoteViews.edit,
				save: NoteViews.save
			})
		]
	});
}
