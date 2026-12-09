package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.WordPress;

/** A typedef of ServerMarkup is ServerMarkup. */
final class LoaderReturnsMarkupAlias {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: LoaderReturnsMarkupAlias.badge,
				render: NegativeViews.loaded
			})
		]
	});

	public static function badge(card:Card):{final html:Html;} {
		return null;
	}
}

typedef Html = ServerMarkup;
