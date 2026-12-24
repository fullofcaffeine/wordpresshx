package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpress.hx.output.ValidatedUrl;
import wordpresshx.WordPress;

/** A render function that takes links as String would print them as text. */
final class RenderLoadedUrlAsText {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: RenderLoadedUrlAsText.links,
				render: NegativeViews.loadedTitles
			})
		]
	});

	public static function links(card:Card):Array<ValidatedUrl> {
		return [];
	}
}
