package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.api.Post;
import wordpresshx.WordPress;

/**
	Compiled with a wordpress-hx-block-renders entry and no
	wordpress-hx-markup-loaded entry, as a rewritten plan without the loader
	would hand them to the reflaxe.php compile of the markup package
	(WordPress.checkMarkupCallbacks): the render function takes the posts
	that the plan no longer passes.
**/
final class MarkupLoaderDropped {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: MarkupLoaderDropped.posts,
				render: NegativeViews.loaded
			})
		]
	});

	public static function posts(card:Card):Array<Post> {
		return [];
	}
}
