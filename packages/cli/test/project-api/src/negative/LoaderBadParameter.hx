package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.api.Post;
import wordpresshx.WordPress;

/** A block's loader takes the attributes record and settings classes, nothing WordPress passes. */
final class LoaderBadParameter {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: LoaderBadParameter.posts,
				render: NegativeViews.loaded
			})
		]
	});

	public static function posts(title:String):Array<Post> {
		return [];
	}
}
