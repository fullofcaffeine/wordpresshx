package shop;

import shop.editor.Deck;
import shop.editor.LockedDeckViews;
import shop.editor.Note;
import shop.editor.NoteViews;
import wordpresshx.WordPress;

/** Inner blocks that a locked template of the edit view would replace; the first variation's follow it. **/
final class VariationsLockedTemplate {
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
						name: "plain",
						title: "Plain deck",
						innerBlocks: [Template.block(Paragraph)]
					},
					{
						name: "headed",
						title: "Headed deck",
						innerBlocks: [Template.block(CoreBlock.Heading), Template.block(Paragraph)]
					}
				],
				edit: LockedDeckViews.edit,
				save: LockedDeckViews.save
			})
		]
	});
}
