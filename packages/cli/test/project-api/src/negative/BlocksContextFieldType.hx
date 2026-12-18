package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import negative.blocks.FloatContext;
import wordpresshx.WordPress;

/** A context field whose type the server cannot check in what WordPress gives the block. */
final class BlocksContextFieldType {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				context: FloatContext,
				edit: NoteViews.edit,
				render: NegativeViews.card
			})
		]
	});
}
