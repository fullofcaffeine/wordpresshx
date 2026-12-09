package typed.cards;

import typed.cards.editor.CardEditor;
import typed.cards.editor.Note;
import typed.cards.editor.NoteViews;
import typed.cards.markup.CardView;
import wordpresshx.WordPress;

/**
	Two blocks in one plugin: a card that the server renders on every page
	view, and a note that saves its HTML in the post.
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
				title: "Typed note",
				category: Text,
				description: "A short note written in Haxe.",
				icon: "edit",
				supports: {
					html: false
				},
				edit: NoteViews.edit,
				save: NoteViews.save
			})
		]
	});
}
