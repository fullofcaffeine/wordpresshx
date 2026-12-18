package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** wphx reads the stylesheet's path while it builds: it must be a string literal. */
final class BlocksStyleNotLiteral {
	static final STYLE = "assets/card.css";

	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				style: STYLE,
				edit: NoteViews.edit,
				render: NegativeViews.card
			})
		]
	});
}
