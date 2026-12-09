package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.SuperglobalCard;
import wordpresshx.WordPress;

/** An attribute named like a variable that the generated render adapter assigns; the error is at the field. */
final class BlocksAttributesSuperglobal {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(SuperglobalCard, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				render: NegativeViews.superglobal
			})
		]
	});
}
