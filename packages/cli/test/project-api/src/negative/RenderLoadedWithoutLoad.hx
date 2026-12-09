package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** Only a loader's result may follow the attributes, besides settings classes. */
final class RenderLoadedWithoutLoad {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				render: NegativeViews.loaded
			})
		]
	});
}
