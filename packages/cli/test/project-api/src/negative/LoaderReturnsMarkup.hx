package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.WordPress;

/** A loader's ServerMarkup was not escaped by server HXX: stock Haxe can make one from any String. */
final class LoaderReturnsMarkup {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: LoaderReturnsMarkup.badges,
				render: NegativeViews.loaded
			})
		]
	});

	public static function badges(card:Card):Array<{final badge:ServerMarkup;}> {
		return [];
	}
}
