package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.api.Post;
import wordpresshx.WordPress;

/** render takes exactly the type the loader returns. */
final class RenderLoadedTypeDiffers {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: RenderLoadedTypeDiffers.posts,
				render: NegativeViews.loadedTitles
			})
		]
	});

	public static function posts(card:Card):Array<Post> {
		return [];
	}
}
