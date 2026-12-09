package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Note;
import wordpresshx.WordPress;

/** A static block shows the HTML it saved; it has no server render. */
final class BlocksStaticWithRender {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Note, {
				title: "Note",
				category: Text,
				edit: NoteViews.edit,
				save: NoteViews.save,
				render: NegativeViews.card
			})
		]
	});
}
