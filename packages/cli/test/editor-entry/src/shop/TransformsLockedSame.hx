package shop;

import shop.editor.Deck;
import shop.editor.LockedDeckViews;
import shop.editor.LockedTrayViews;
import shop.editor.TagTransforms;
import shop.editor.Tray;
import wordpresshx.WordPress;

/**
	A deck and a tray that both lock a template of one paragraph: a deck
	becomes a tray, whose template keeps the deck's paragraph.
**/
final class TransformsLockedSame {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Deck, {
				title: "Deck",
				category: Design,
				transforms: {
					to: [{block: Tray, transform: TagTransforms.trayOf}]
				},
				edit: LockedDeckViews.edit,
				save: LockedDeckViews.save
			}),
			Blocks.staticBlock(Tray, {
				title: "Tray",
				category: Design,
				edit: LockedTrayViews.edit,
				save: LockedTrayViews.save
			})
		]
	});
}
