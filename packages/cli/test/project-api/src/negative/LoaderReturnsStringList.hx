package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** reflaxe.php declares an Array<String> parameter without the PHPDoc type PHPStan requires. */
final class LoaderReturnsStringList {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: LoaderReturnsStringList.titles,
				render: NegativeViews.loaded
			})
		]
	});

	public static function titles(card:Card):Array<String> {
		return [card.title];
	}
}
