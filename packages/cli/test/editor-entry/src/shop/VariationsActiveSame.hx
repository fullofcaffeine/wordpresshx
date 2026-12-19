package shop;

import shop.editor.Deck;
import shop.editor.DeckViews;
import shop.editor.Note;
import shop.editor.NoteViews;
import wordpresshx.WordPress;

/** Two variations whose isActive attributes have the same values. **/
final class VariationsActiveSame {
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
						attributes: {tone: "note"},
						isActive: ["tone"]
					},
					{
						name: "loud",
						title: "Loud deck",
						attributes: {tone: "note", columns: 2},
						isActive: ["tone"]
					}
				],
				edit: DeckViews.edit,
				save: DeckViews.save
			})
		]
	});
}
