package negative;

import fixture.editor.NoteViews;
import fixture.markup.InlineViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** A render function must be a normal static method, not inline. */
final class MarkupInlineRender {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				render: InlineViews.card
			})
		]
	});
}
