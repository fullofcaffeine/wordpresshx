package shop;

import shop.editor.Deck;
import shop.editor.DeckViews;
import shop.editor.Note;
import shop.editor.NoteViews;
import wordpresshx.WordPress;

/** A variation with a scope written twice. **/
final class VariationsScopeTwice {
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
						name: "notes",
						title: "Note deck",
						scope: [Inserter, Inserter]
					}
				],
				edit: DeckViews.edit,
				save: DeckViews.save
			})
		]
	});
}
