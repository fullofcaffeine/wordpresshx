package shop;

import shop.editor.Deck;
import shop.editor.DeckViews;
import shop.editor.Tag;
import shop.editor.TagList;
import shop.editor.TagListViews;
import shop.editor.TagTransforms;
import shop.editor.TagViews;
import wordpresshx.WordPress;

/** A transform from a deck, which holds blocks, into a tag, which shows none. **/
final class TransformsInnerLost {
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
			Blocks.staticBlock(Deck, {
				title: "Deck",
				category: Design,
				transforms: {
					to: [
						{
							block: Tag,
							transform: TagTransforms.tagOf
						}
					]
				},
				edit: DeckViews.edit,
				save: DeckViews.save
			})
		]
	});
}
