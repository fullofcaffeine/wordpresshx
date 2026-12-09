package typed.cards;

import typed.cards.editor.CardEditor;
import typed.cards.editor.Note;
import typed.cards.editor.NoteViews;
import typed.cards.markup.CardView;
import wordpresshx.WordPress;

/**
	Two blocks in one plugin: a card that the server renders on every page
	view, and a note that saves its HTML in the post; and two editor
	entries, a function that runs when the editor loads and a sidebar, which
	the editor extensions script runs beside the block script.
**/
final class Site {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Typed card",
				category: Widgets,
				description: "A card rendered on the server by Haxe.",
				icon: "index-card",
				supports: {
					html: false
				},
				edit: CardEditor.edit,
				render: CardView.render
			}),
			Blocks.staticBlock(Note, {
				title: "Card note",
				category: Text,
				description: "A short note written in Haxe.",
				icon: "edit",
				supports: {
					html: false
				},
				edit: NoteViews.edit,
				save: NoteViews.save
			})
		],
		editor: [
			Editor.onLoad(CardEditor.announce),
			Editor.sidebar(CardEditor.panel, {title: "Typed cards", postTypes: ["post"]})
		]
	});
}
