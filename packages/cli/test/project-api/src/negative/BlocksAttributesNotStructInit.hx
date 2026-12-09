package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.PlainCard;
import wordpresshx.WordPress;

/** The attributes record of a dynamic block breaks a rule; the error is at the class. */
final class BlocksAttributesNotStructInit {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(PlainCard, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				render: NegativeViews.card
			})
		]
	});
}
