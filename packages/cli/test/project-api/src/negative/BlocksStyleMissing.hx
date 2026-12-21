package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** The stylesheet is a file of the project. */
final class BlocksStyleMissing {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				style: "assets/missing.css",
				edit: NoteViews.edit,
				render: NegativeViews.card
			})
		]
	});
}
