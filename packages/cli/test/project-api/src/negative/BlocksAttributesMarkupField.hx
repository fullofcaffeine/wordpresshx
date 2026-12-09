package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.MarkupFieldCard;
import wordpresshx.WordPress;

/** The attributes record of a dynamic block breaks a rule; the error is at the class. */
final class BlocksAttributesMarkupField {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(MarkupFieldCard, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				render: NegativeViews.card
			})
		]
	});
}
