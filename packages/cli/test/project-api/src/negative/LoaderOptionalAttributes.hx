package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.api.Post;
import wordpresshx.WordPress;

/** The adapter always passes the attributes. */
final class LoaderOptionalAttributes {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: LoaderOptionalAttributes.posts,
				render: NegativeViews.loaded
			})
		]
	});

	public static function posts(?card:Card):Array<Post> {
		return [];
	}
}
