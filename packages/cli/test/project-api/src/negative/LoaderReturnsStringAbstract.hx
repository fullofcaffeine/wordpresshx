package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** An abstract over String, unless it is an enum abstract, can hold every String. */
final class LoaderReturnsStringAbstract {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: LoaderReturnsStringAbstract.labels,
				render: NegativeViews.loaded
			})
		]
	});

	public static function labels(card:Card):Array<{final label:Label;}> {
		return [];
	}
}

abstract Label(String) from String {}
