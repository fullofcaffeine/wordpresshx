package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** A dynamic block saves no HTML. */
final class BlocksDynamicWithSave {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				save: NoteViews.save,
				render: NegativeViews.card
			})
		]
	});
}
