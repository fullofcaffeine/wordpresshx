package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.api.Post;
import wordpresshx.WordPress;

/**
	Compiled with a wordpress-hx-markup-loaded entry whose post status admits
	only "publish", as a rewritten plan would hand it to the reflaxe.php
	compile of the markup package (WordPress.checkMarkupCallbacks), which
	checks the render function's parameter against it.
**/
final class MarkupLoadedNarrowed {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: MarkupLoadedNarrowed.posts,
				render: NegativeViews.loaded
			})
		]
	});

	public static function posts(card:Card):Array<Post> {
		return [];
	}
}
