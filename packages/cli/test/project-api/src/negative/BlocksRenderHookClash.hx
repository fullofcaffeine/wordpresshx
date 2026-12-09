package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** A hook callback named like the block's render adapter would share its PHP method. */
final class BlocksRenderHookClash {
	public static final definition = WordPress.plugin({
		hooks: [Hook.filter(Hooks.theTitle, renderCard)],
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				render: NegativeViews.card
			})
		]
	});

	public static function renderCard(title:String):String {
		return title;
	}
}
