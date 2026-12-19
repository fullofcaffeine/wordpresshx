package shop;

import shop.editor.Deck;
import shop.editor.DeckViews;
import shop.editor.Note;
import shop.editor.NoteViews;
import wordpresshx.WordPress;

/** Inner blocks on a variation that only the toolbar's switcher offers. **/
final class VariationsTransformInner {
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
						name: "quiet",
						title: "Quiet deck",
						innerBlocks: [Template.block(Note)],
						scope: [Transform]
					}
				],
				edit: DeckViews.edit,
				save: DeckViews.save
			})
		]
	});
}
