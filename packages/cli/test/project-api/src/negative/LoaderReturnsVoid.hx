package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** A loader returns the data the markup function takes. */
final class LoaderReturnsVoid {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: LoaderReturnsVoid.nothing,
				render: NegativeViews.loaded
			})
		]
	});

	public static function nothing(card:Card):Void {}
}
