package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpress.hx.hxx.TemplateTagHtml;
import wordpresshx.WordPress;

/** A plugin loader's TemplateTagHtml would be printed as HTML that a template tag rendered, without escaping; only a theme's template reader makes one. */
final class LoaderReturnsTemplateTagHtml {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: LoaderReturnsTemplateTagHtml.entries,
				render: NegativeViews.loaded
			})
		]
	});

	public static function entries(card:Card):Array<{final pagination:TemplateTagHtml;}> {
		return [];
	}
}
