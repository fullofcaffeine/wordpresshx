package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.api.Post;
import wordpresshx.WordPress;

/** Markup takes no null. */
final class LoaderReturnsNull {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: LoaderReturnsNull.first,
				render: NegativeViews.loaded
			})
		]
	});

	public static function first(card:Card):Null<Post> {
		return null;
	}
}
