package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** `style` is a path from the project root, not a `block.json` file reference. */
final class BlocksStyleFileReference {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				style: "file:./style.css",
				edit: NoteViews.edit,
				render: NegativeViews.card
			})
		]
	});
}
