package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** my-card and mycard both get the PHP render adapter renderMyCard, and PHP ignores case. */
final class BlocksRenderAdapterClash {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				name: "hook-tracer/my-card",
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				render: NegativeViews.card
			}),
			Blocks.dynamicBlock(Card, {
				name: "hook-tracer/mycard",
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				render: NegativeViews.card
			})
		]
	});
}
