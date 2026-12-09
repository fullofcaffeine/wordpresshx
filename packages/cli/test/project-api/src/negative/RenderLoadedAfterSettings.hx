package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.api.Post;
import wordpresshx.WordPress;

/** The loader's result comes before the settings objects. */
final class RenderLoadedAfterSettings {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: RenderLoadedAfterSettings.posts,
				render: NegativeViews.loadedAfterSettings
			})
		]
	});

	public static function posts(card:Card):Array<Post> {
		return [];
	}
}
