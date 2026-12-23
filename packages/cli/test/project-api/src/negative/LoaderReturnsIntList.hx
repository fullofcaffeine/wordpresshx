package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** A loader returns records or String values, and an Int is neither. */
final class LoaderReturnsIntList {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: LoaderReturnsIntList.counts,
				render: NegativeViews.loaded
			})
		]
	});

	public static function counts(card:Card):Array<Int> {
		return [card.count];
	}
}
