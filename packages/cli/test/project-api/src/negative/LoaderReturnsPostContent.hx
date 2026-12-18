package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpress.hx.hxx.PostContent;
import wordpresshx.WordPress;

/** A plugin loader's PostContent would be printed as a post's rendered content, without escaping; only a theme's template reader makes one. */
final class LoaderReturnsPostContent {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: LoaderReturnsPostContent.entries,
				render: NegativeViews.loaded
			})
		]
	});

	public static function entries(card:Card):Array<{final content:PostContent;}> {
		return [];
	}
}
