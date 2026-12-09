package negative;

import fixture.editor.NoteViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** Only the markup package compiles with escaping server HXX. */
final class BlocksRenderNotMarkup {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				render: BlocksRenderNotMarkup.show
			})
		]
	});

	public static function show(card:Card):String {
		return card.title;
	}
}
