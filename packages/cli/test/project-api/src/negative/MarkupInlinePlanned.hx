package negative;

import fixture.editor.NoteViews;
import fixture.markup.InlineViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/**
	Compiled with a wordpress-hx-block-renders entry that names the inline
	InlineViews.card, as a rewritten plan would hand it to the reflaxe.php
	compile of the markup package (WordPress.checkMarkupCallbacks), which
	keeps the inline that the stock compile removes.
**/
final class MarkupInlinePlanned {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				render: InlineViews.plainCard
			})
		]
	});
}
