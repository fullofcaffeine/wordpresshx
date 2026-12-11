package negative;

import fixture.editor.NoteViews;
import negative.blocks.Note;
import wordpresshx.WordPress;

/** An earlier saved form that has no arguments yet. */
final class BlocksDeprecationWithoutArguments {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Note, {
				title: "Note",
				category: Text,
				edit: NoteViews.edit,
				save: NoteViews.save,
				deprecations: [Blocks.deprecated()]
			})
		]
	});
}
