package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.api.Post;
import wordpresshx.WordPress;

/** A loader must be a normal static method, not inline. */
final class LoaderInline {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: LoaderInline.posts,
				render: NegativeViews.loaded
			})
		]
	});

	public static inline function posts(card:Card):Array<Post> {
		return [];
	}
}
