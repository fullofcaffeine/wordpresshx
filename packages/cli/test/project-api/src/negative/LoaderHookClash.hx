package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.api.Post;
import wordpresshx.WordPress;

/** A hook callback named like the block's loader method would share its PHP method. */
final class LoaderHookClash {
	public static final definition = WordPress.plugin({
		hooks: [Hook.filter(Hooks.theTitle, loadCard)],
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: LoaderHookClash.posts,
				render: NegativeViews.loaded
			})
		]
	});

	public static function posts(card:Card):Array<Post> {
		return [];
	}

	public static function loadCard(title:String):String {
		return title;
	}
}
