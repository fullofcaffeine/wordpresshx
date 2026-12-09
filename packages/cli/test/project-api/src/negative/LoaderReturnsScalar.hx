package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** A loader returns a record or an Array. */
final class LoaderReturnsScalar {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: LoaderReturnsScalar.title,
				render: NegativeViews.loaded
			})
		]
	});

	public static function title(card:Card):String {
		return card.title;
	}
}
