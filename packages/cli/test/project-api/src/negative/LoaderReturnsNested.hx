package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** reflaxe.php takes no record inside a record. */
final class LoaderReturnsNested {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: LoaderReturnsNested.authored,
				render: NegativeViews.loaded
			})
		]
	});

	public static function authored(card:Card):Array<{final title:String; final author:{final name:String;};}> {
		return [];
	}
}
