package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** The inner content is always passed, empty when the block has none: the parameter cannot be optional. */
final class BlocksContentOptional {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				render: NegativeViews.optionalContent
			})
		]
	});
}
