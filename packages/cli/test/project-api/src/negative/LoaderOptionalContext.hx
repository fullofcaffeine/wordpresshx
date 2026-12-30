package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import negative.blocks.CardContext;
import wordpresshx.api.Post;
import wordpresshx.WordPress;

/** A loader can take a required context only after the block's attributes. */
final class LoaderOptionalContext {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				context: CardContext,
				edit: NoteViews.edit,
				load: LoaderOptionalContext.posts,
				render: NegativeViews.loadedInContext
			})
		]
	});

	public static function posts(card:Card, ?context:CardContext):Array<Post> {
		return [];
	}
}
