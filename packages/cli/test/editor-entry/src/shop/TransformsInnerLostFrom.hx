package shop;

import shop.editor.Deck;
import shop.editor.DeckViews;
import shop.editor.Tag;
import shop.editor.TagList;
import shop.editor.TagListViews;
import shop.editor.TagTransforms;
import shop.editor.TagViews;
import wordpresshx.WordPress;

/** A `from` transform from a deck, which holds blocks, into a tag, which shows none. **/
final class TransformsInnerLostFrom {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Tag, {
				title: "Tag",
				category: Text,
				transforms: {
					from: [
						{
							block: Deck,
							transform: TagTransforms.tagOf
						}
					]
				},
				edit: TagViews.edit,
				save: TagViews.save
			}),
			Blocks.staticBlock(TagList, {
				title: "Tag list",
				category: Text,
				edit: TagListViews.edit,
				save: TagListViews.save
			}),
			Blocks.staticBlock(Deck, {
				title: "Deck",
				category: Design,
				edit: DeckViews.edit,
				save: DeckViews.save
			})
		]
	});
}
