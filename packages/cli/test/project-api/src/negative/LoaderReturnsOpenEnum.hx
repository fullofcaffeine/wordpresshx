package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** An enum abstract that converts from String can hold a value that is none of its constants. */
final class LoaderReturnsOpenEnum {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: LoaderReturnsOpenEnum.states,
				render: NegativeViews.loaded
			})
		]
	});

	public static function states(card:Card):Array<{final state:State;}> {
		return [];
	}
}

enum abstract State(String) from String {
	final Open = "open";
}
