package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** The view script runs in the browser: its function belongs to the editor package, not the markup package. */
final class BlocksViewScriptInMarkup {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				viewScript: NegativeViews.card,
				edit: NoteViews.edit,
				render: NegativeViews.card
			})
		]
	});
}
