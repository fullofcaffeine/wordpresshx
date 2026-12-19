package shop;

import shop.editor.Deck;
import shop.editor.LockedDeckViews;
import shop.editor.Tag;
import shop.editor.TagList;
import shop.editor.TagListViews;
import shop.editor.TagTransforms;
import shop.editor.TagViews;
import shop.editor.Tray;
import shop.editor.TrayViews;
import wordpresshx.WordPress;

/** A transform from a tray, which holds blocks, into a deck whose edit view locks its template. **/
final class TransformsLockedTarget {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Tag, {
				title: "Tag",
				category: Text,
				edit: TagViews.edit,
				save: TagViews.save
			}),
			Blocks.staticBlock(TagList, {
				title: "Tag list",
				category: Text,
				edit: TagListViews.edit,
				save: TagListViews.save
			}),
			Blocks.staticBlock(Tray, {
				title: "Tray",
				category: Design,
				transforms: {
					to: [
						{
							block: Deck,
							transform: TagTransforms.deckOf
						}
					]
				},
				edit: TrayViews.edit,
				save: TrayViews.save
			}),
			Blocks.staticBlock(Deck, {
				title: "Deck",
				category: Design,
				edit: LockedDeckViews.edit,
				save: LockedDeckViews.save
			})
		]
	});
}
