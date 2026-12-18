package negative;

import fixture.editor.NoteViews;
import negative.blocks.CardContext;
import negative.blocks.Note;
import wordpresshx.WordPress;

/** A static block shows the HTML it saved: no render function receives a context. */
final class BlocksContextStatic {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Note, {
				title: "Note",
				category: Text,
				context: CardContext,
				edit: NoteViews.edit,
				save: NoteViews.save
			})
		]
	});
}
