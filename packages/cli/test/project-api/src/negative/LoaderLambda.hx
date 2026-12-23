package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.api.Posts;
import wordpresshx.WordPress;

/** A loader is a named static function; inline loaders are not supported yet. */
final class LoaderLambda {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: (card:Card) -> Posts.list(Post, {perPage: card.count}).posts,
				render: NegativeViews.loaded
			})
		]
	});
}
