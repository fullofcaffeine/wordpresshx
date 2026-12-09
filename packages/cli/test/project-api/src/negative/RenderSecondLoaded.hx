package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.api.Post;
import wordpresshx.WordPress;

/** After the attributes record and the loader's result, a render function takes only settings classes. */
final class RenderSecondLoaded {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: RenderSecondLoaded.posts,
				render: NegativeViews.loadedTwice
			})
		]
	});

	public static function posts(card:Card):Array<Post> {
		return [];
	}
}
