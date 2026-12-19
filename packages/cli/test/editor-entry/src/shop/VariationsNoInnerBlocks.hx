package shop;

import shop.editor.Deck;
import shop.editor.DeckViews;
import shop.editor.Note;
import shop.editor.NoteViews;
import wordpresshx.WordPress;

/** A variation with inner blocks on a block whose edit view shows none. **/
final class VariationsNoInnerBlocks {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Note, {
				title: "Note",
				category: Text,
				variations: [
					{
						name: "pair",
						title: "Note pair",
						innerBlocks: [Template.block(Paragraph)]
					}
				],
				edit: NoteViews.edit,
				save: NoteViews.save
			}),
			Blocks.staticBlock(Deck, {
				title: "Deck",
				category: Design,
				allowedBlocks: [Note, Paragraph, CoreBlock.Heading],
				variations: [{name: "notes", title: "Note deck"}],
				edit: DeckViews.edit,
				save: DeckViews.save
			})
		]
	});
}
