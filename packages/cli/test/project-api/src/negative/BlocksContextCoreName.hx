package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import negative.blocks.CoreNameContext;
import wordpresshx.WordPress;

/** A context field named nearly like WordPress's postId is never filled. */
final class BlocksContextCoreName {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				context: CoreNameContext,
				edit: NoteViews.edit,
				render: NegativeViews.card
			})
		]
	});
}
