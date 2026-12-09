package negative;

import fixture.editor.FAQItem;
import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import wordpresshx.WordPress;

/** The server reads a dynamic block's attributes, so its class cannot be browser code. */
final class BlocksDynamicAttributesInEditor {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(FAQItem, {
				title: "Question",
				category: Text,
				edit: NoteViews.edit,
				render: NegativeViews.card
			})
		]
	});
}
