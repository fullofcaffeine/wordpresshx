package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.api.Post;
import wordpresshx.WordPress;

/** With a loader, render takes its result after the attributes. */
final class RenderMissingLoaded {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: RenderMissingLoaded.posts,
				render: NegativeViews.card
			})
		]
	});

	public static function posts(card:Card):Array<Post> {
		return [];
	}
}
