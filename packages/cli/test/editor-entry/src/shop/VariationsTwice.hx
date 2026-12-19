package shop;

import shop.editor.Deck;
import shop.editor.DeckViews;
import shop.editor.Note;
import shop.editor.NoteViews;
import wordpresshx.WordPress;

/** A variation named twice. **/
final class VariationsTwice {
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
					{name: "notes", title: "Note deck"},
					{name: "notes", title: "Another note deck, which has a title long enough for a line of its own"}
				],
				edit: DeckViews.edit,
				save: DeckViews.save
			})
		]
	});
}
