package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import negative.blocks.CoreTypeContext;
import wordpresshx.WordPress;

/** A context field named like WordPress's postId must have its type. */
final class BlocksContextCoreType {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				context: CoreTypeContext,
				edit: NoteViews.edit,
				render: NegativeViews.card
			})
		]
	});
}
