package shop;

import shop.editor.Deck;
import shop.editor.DeckViews;
import shop.editor.Note;
import shop.editor.NoteViews;
import wordpresshx.WordPress;

/** Inner blocks on a variation of the placeholder's picker and the toolbar's switcher, neither of which creates them. **/
final class VariationsBlockInner {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Note, {
				title: "Note",
				category: Text,
				edit: NoteViews.edit,
				save: NoteViews.save
			}),
			Blocks.staticBlock(Deck, {
				title: "Deck",
				category: Design,
				allowedBlocks: [Note, Paragraph, CoreBlock.Heading],
				variations: [
					{
						name: "picked",
						title: "Picked deck",
						innerBlocks: [Template.block(Note)],
						scope: [VariationScope.Block, Transform]
					}
				],
				edit: DeckViews.edit,
				save: DeckViews.save
			})
		]
	});
}
