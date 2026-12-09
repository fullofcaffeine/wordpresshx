package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.StaticCard;
import wordpresshx.WordPress;

/** The attributes record of a dynamic block breaks a rule; the error is at the class. */
final class BlocksAttributesStaticMember {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(StaticCard, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				render: NegativeViews.card
			})
		]
	});
}
