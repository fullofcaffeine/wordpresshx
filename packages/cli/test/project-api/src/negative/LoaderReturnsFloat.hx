package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** A Float cannot reach markup. */
final class LoaderReturnsFloat {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: LoaderReturnsFloat.ratios,
				render: NegativeViews.loaded
			})
		]
	});

	public static function ratios(card:Card):Array<{final ratio:Float;}> {
		return [];
	}
}
