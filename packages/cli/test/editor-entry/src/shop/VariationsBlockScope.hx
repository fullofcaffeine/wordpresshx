package shop;

import shop.editor.Deck;
import shop.editor.DeckViews;
import shop.editor.Note;
import shop.editor.NoteViews;
import wordpresshx.WordPress;

/** A variation only for the placeholder's picker, which a WordPressHx block does not show. **/
final class VariationsBlockScope {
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
						scope: [VariationScope.Block]
					}
				],
				edit: DeckViews.edit,
				save: DeckViews.save
			})
		]
	});
}
