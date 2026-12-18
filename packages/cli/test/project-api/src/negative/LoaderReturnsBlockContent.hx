package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpress.hx.hxx.BlockContent;
import wordpresshx.WordPress;

/** A loader's BlockContent would be printed as HTML that WordPress rendered, without escaping. */
final class LoaderReturnsBlockContent {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: LoaderReturnsBlockContent.contents,
				render: NegativeViews.loaded
			})
		]
	});

	public static function contents(card:Card):Array<{final content:BlockContent;}> {
		return [];
	}
}
