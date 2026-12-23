package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.api.RenderedContent;
import wordpresshx.WordPress;

/** A render function that takes rendered content as String would print its tags as text. */
final class RenderLoadedContentAsText {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: RenderLoadedContentAsText.contents,
				render: NegativeViews.loadedTitles
			})
		]
	});

	public static function contents(card:Card):Array<RenderedContent> {
		return [];
	}
}
