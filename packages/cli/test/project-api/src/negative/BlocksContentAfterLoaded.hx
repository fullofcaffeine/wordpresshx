package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.api.Post;
import wordpresshx.WordPress;

/** The inner content comes before the loader's result. */
final class BlocksContentAfterLoaded {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: BlocksContentAfterLoaded.posts,
				render: NegativeViews.contentAfterLoaded
			})
		]
	});

	public static function posts(card:Card):Array<Post> {
		return [];
	}
}
