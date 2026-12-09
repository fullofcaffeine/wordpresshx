package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** render takes the attributes as one record, not one parameter per attribute. */
final class BlocksRenderFirstParameter {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				render: NegativeViews.titled
			})
		]
	});
}
