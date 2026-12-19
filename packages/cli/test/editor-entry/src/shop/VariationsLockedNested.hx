package shop;

import shop.editor.Bin;
import shop.editor.BinViews;
import shop.editor.Deck;
import shop.editor.DeckViews;
import wordpresshx.WordPress;

/** Inner blocks given to a block inside the variation whose own edit view locks its template. **/
final class VariationsLockedNested {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Bin, {
				title: "Bin",
				category: Design,
				edit: BinViews.edit,
				save: BinViews.save
			}),
			Blocks.staticBlock(Deck, {
				title: "Deck",
				category: Design,
				variations: [
					{
						name: "binned",
						title: "Binned deck",
						innerBlocks: [Template.block(Bin, {}, [Template.block(CoreBlock.Heading)])]
					}
				],
				edit: DeckViews.edit,
				save: DeckViews.save
			})
		]
	});
}
