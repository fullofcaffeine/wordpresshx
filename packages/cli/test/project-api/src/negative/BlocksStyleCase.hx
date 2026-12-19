package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** The path names the stylesheet with its exact letter case, which Linux requires and macOS does not. */
final class BlocksStyleCase {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				style: "assets/Card.css",
				edit: NoteViews.edit,
				render: NegativeViews.card
			})
		]
	});
}
