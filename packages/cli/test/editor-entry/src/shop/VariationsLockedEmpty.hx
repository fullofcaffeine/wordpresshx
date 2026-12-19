package shop;

import shop.editor.Deck;
import shop.editor.EmptyGroupDeckViews;
import wordpresshx.WordPress;

/** Inner blocks inside a group whose locked template writes an empty list, which removes them. **/
final class VariationsLockedEmpty {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Deck, {
				title: "Deck",
				category: Design,
				variations: [
					{
						name: "grouped",
						title: "Grouped deck",
						innerBlocks: [Template.block(Group, {}, [Template.block(Paragraph)])]
					}
				],
				edit: EmptyGroupDeckViews.edit,
				save: EmptyGroupDeckViews.save
			})
		]
	});
}
