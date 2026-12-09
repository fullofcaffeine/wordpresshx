package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.api.Post;
import wordpresshx.WordPress;

/** The adapter never passes null, so the parameter that takes the loader's result is not nullable. */
final class RenderLoadedNullable {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: RenderLoadedNullable.posts,
				render: NegativeViews.loadedNullable
			})
		]
	});

	public static function posts(card:Card):Array<Post> {
		return [];
	}
}
