package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpresshx.WordPress;

/** Markup cannot read WordPress, so a loader is not in the markup package. */
final class LoaderInMarkup {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: NegativeViews.titles,
				render: NegativeViews.loadedTitles
			})
		]
	});
}
