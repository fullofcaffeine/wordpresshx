package typed.cards;

import typed.cards.editor.CardEditor;
import typed.cards.editor.CardFront;
import typed.cards.editor.Note;
import typed.cards.editor.NoteViews;
import typed.cards.markup.CardView;
import wordpresshx.WordPress;

/**
	Two blocks in one plugin: a card that the server renders on every page
	view, and a note that saves its HTML in the post; and two editor
	entries, a function that runs when the editor loads and a sidebar, which
	the editor extensions script runs beside the block script. The card's
	block supports reach its server-rendered wrapper element, and the note's
	its saved one, as WordPress applies them to any block. The card also
	receives the post and query it is shown in and its inner blocks' markup,
	has a stylesheet and a view script, and previews its server markup in
	the editor; the note has none of these.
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
					html: false,
					anchor: true,
					// Only the editor compile types block metadata, so the alignment is named with its package.
					align: [
						wordpress.hx.gutenberg.block.BlockAlignment.Wide,
						wordpress.hx.gutenberg.block.BlockAlignment.Full
					],
					color: {background: true, text: true},
					spacing: {margin: true, padding: true}
				},
				// The context values the render function receives, the card's stylesheet in the project's asset
				// root, which WordPress loads in the editor and on the front end, and the function that the
				// plugin's view script runs on public pages.
				context: CardContext,
				style: "assets/card.css",
				viewScript: CardFront.start,
				edit: CardEditor.edit,
				render: CardView.render
			}),
			Blocks.staticBlock(Note, {
				title: "Card note",
				category: Text,
				description: "A short note written in Haxe.",
				icon: "edit",
				supports: {
					html: false,
					color: {background: true}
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
