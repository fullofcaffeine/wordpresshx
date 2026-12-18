package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** `usesContext` written by hand: the render function would not receive the values typed. */
final class BlocksUsesContextWritten {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				usesContext: ["postId"],
				edit: NoteViews.edit,
				render: NegativeViews.card
			})
		]
	});
}
