package shop;

import shop.editor.Deck;
import shop.editor.DeckViews;
import shop.editor.Note;
import shop.editor.NoteViews;
import wordpresshx.WordPress;

/** A variation whose inner blocks the block's allowedBlocks leaves out. **/
final class VariationsTemplateAllowed {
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
						name: "quoted",
						title: "Quoted deck",
						innerBlocks: [Template.block(Quote)]
					}
				],
				edit: DeckViews.edit,
				save: DeckViews.save
			})
		]
	});
}
