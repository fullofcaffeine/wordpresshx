package negative;

import fixture.editor.NoteViews;
import negative.blocks.My_Card;
import wordpresshx.WordPress;

/** My_Card would be my_-card, which is not a block name; the error suggests a valid one. */
final class BlocksDerivedNameUnderscore {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(My_Card, {
				title: "Card",
				category: Text,
				edit: NoteViews.edit,
				save: NoteViews.save
			})
		]
	});
}
