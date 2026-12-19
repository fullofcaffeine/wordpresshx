package shop;

import shop.editor.Deck;
import shop.editor.DeckViews;
import shop.editor.Note;
import shop.editor.NoteViews;
import wordpresshx.WordPress;

/** An inner block of a variation with an attribute that the block does not have. **/
final class VariationsTemplateAttribute {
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
						innerBlocks: [Template.block(Note, {txt: "First"})]
					}
				],
				edit: DeckViews.edit,
				save: DeckViews.save
			})
		]
	});
}
