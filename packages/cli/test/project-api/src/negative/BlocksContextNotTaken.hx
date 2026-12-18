package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import negative.blocks.CardContext;
import wordpresshx.WordPress;

/** The block declares its context, but the render function does not take it after the attributes. */
final class BlocksContextNotTaken {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				context: CardContext,
				edit: NoteViews.edit,
				render: NegativeViews.card
			})
		]
	});
}
