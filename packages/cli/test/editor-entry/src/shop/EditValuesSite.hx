package shop;

import shop.editor.Deck;
import shop.editor.EditValuesViews;
import shop.editor.Gauge;
import shop.editor.Note;
import shop.editor.NoteViews;
import wordpresshx.WordPress;

/**
	A deck and a gauge whose edit views write ordinary attribute values with
	`EditAttributes.set`, and a template of the deck that gives notes their
	text: each compiles.
**/
final class EditValuesSite {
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
				edit: EditValuesViews.deck,
				save: EditValuesViews.deckSave
			}),
			Blocks.staticBlock(Gauge, {
				title: "Gauge",
				category: Widgets,
				edit: EditValuesViews.gauge,
				save: EditValuesViews.gaugeSave
			})
		]
	});
}
