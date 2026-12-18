package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** A block's stylesheet is a `.css` file that WordPress serves as it is. */
final class BlocksStyleNotCss {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				style: "assets/card.scss",
				edit: NoteViews.edit,
				render: NegativeViews.card
			})
		]
	});
}
