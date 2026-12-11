package negative;

import fixture.editor.NoteViews;
import negative.blocks.Card;
import negative.blocks.Note;
import wordpresshx.WordPress;

/** An earlier saved form whose options are not written yet. */
final class BlocksDeprecationWithoutOptions {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Note, {
				title: "Note",
				category: Text,
				edit: NoteViews.edit,
				save: NoteViews.save,
				deprecations: [Blocks.deprecated(Card)]
			})
		]
	});
}
