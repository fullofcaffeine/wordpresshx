package negative;

import fixture.editor.NoteViews;
import negative.blocks.Card;
import negative.blocks.Note;
import wordpresshx.WordPress;

/** The options of an earlier saved form written as `null`, which is not an object literal. */
final class BlocksDeprecationOptionsNull {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Note, {
				title: "Note",
				category: Text,
				edit: NoteViews.edit,
				save: NoteViews.save,
				deprecations: [Blocks.deprecated(Card, null)]
			})
		]
	});
}
