package shop;

import shop.Banner;
import shop.editor.BannerEditor;
import shop.editor.Deck;
import shop.editor.DeckViews;
import shop.editor.Gauge;
import shop.editor.GaugeAccent;
import shop.editor.GaugeViews;
import shop.editor.Note;
import shop.editor.NoteViews;
import shop.markup.BannerView;
import wordpresshx.WordPress;

/**
	Block variations: a default note deck that holds two notes, a quiet deck
	only for transforms, and a headed deck for the inserter and the block, each
	with typed attributes and an `isActive` over them; a gauge whose variation
	sets an enum, a float, negative numbers and arrays, and one with the same
	accent told apart by a second `isActive` attribute, both defaults in the
	inserter, which lists both; and a dynamic banner.
**/
final class VariationsSite {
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
						description: "A deck of two notes.",
						icon: "index-card",
						attributes: {tone: "note", columns: 2, framed: true},
						innerBlocks: [Template.block(Note, {text: "First"}), Template.block(Note)],
						isActive: ["tone"],
						isDefault: true
					},
					{
						name: 'quiet',
						title: 'Quiet deck',
						attributes: {tone: "quiet"},
						scope: [Transform],
						isActive: ["tone"]
					},
					{
						name: "headed",
						title: "Headed deck",
						attributes: {tone: "headed", columns: 1},
						innerBlocks: [Template.block(CoreBlock.Heading), Template.block(Paragraph, {}, [])],
						scope: [Inserter, VariationScope.Block],
						isActive: ["tone", "columns"]
					}
				],
				edit: DeckViews.edit,
				save: DeckViews.save
			}),
			Blocks.staticBlock(Gauge, {
				title: "Gauge",
				category: Widgets,
				variations: [
					{
						name: "alert",
						title: "Alert gauge",
						attributes: {
							accent: Alert,
							ratio: -0.25,
							offset: -3,
							marks: [1, -2, 3],
							accents: [Alert, GaugeAccent.Plain]
						},
						isActive: ["accent"],
						isDefault: true
					},
					{
						name: "tilted",
						title: "Tilted alert gauge",
						attributes: {accent: GaugeAccent.Alert, ratio: 1.5, marks: []},
						scope: [Inserter],
						isActive: ["accent", "ratio"],
						isDefault: true
					}
				],
				edit: GaugeViews.edit,
				save: GaugeViews.save
			}),
			Blocks.dynamicBlock(Banner, {
				title: "Banner",
				category: Widgets,
				variations: [
					{
						name: 'sale',
						title: 'Sale banner',
						attributes: {headline: "Half price"},
						scope: [Inserter]
					}
				],
				edit: BannerEditor.edit,
				render: BannerView.render
			})
		]
	});
}
