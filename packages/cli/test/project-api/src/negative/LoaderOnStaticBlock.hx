package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.api.Post;
import wordpresshx.WordPress;

/** A static block's front end is saved HTML, so it reads no data. */
final class LoaderOnStaticBlock {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				save: NoteViews.save,
				load: LoaderOnStaticBlock.posts
			})
		]
	});

	public static function posts(card:Card):Array<Post> {
		return [];
	}
}
