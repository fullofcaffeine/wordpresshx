package negative;

import fixture.editor.NoteViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** A dynamic block needs the function that writes its HTML. */
final class BlocksMissingRender {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {title: "Card", category: Widgets, edit: NoteViews.edit})
		]
	});
}
