package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpress.hx.output.ValidatedUrl;
import wordpresshx.WordPress;

/** A loader's ValidatedUrl did not pass the URL rule. */
final class LoaderReturnsUrl {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: LoaderReturnsUrl.links,
				render: NegativeViews.loaded
			})
		]
	});

	public static function links(card:Card):Array<{final url:ValidatedUrl;}> {
		return [];
	}
}
