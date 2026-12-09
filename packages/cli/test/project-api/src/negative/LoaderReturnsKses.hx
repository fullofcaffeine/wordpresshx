package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import wordpress.hx.output.KsesHtml;
import wordpress.hx.output.PostContentPolicy;
import wordpresshx.WordPress;

/** A loader's KsesHtml is HTML that markup would trust. */
final class LoaderReturnsKses {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: LoaderReturnsKses.content,
				render: NegativeViews.loaded
			})
		]
	});

	public static function content(card:Card):{final html:KsesHtml<PostContentPolicy>;} {
		return null;
	}
}
