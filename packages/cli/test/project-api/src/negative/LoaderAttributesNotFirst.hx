package negative;

import fixture.editor.NoteViews;
import fixture.markup.NegativeViews;
import negative.blocks.Card;
import fixture.settings.GreetingSettings;
import wordpresshx.api.Post;
import wordpresshx.WordPress;

/** The attributes record comes first. */
final class LoaderAttributesNotFirst {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Card, {
				title: "Card",
				category: Widgets,
				edit: NoteViews.edit,
				load: LoaderAttributesNotFirst.posts,
				render: NegativeViews.loaded
			})
		]
	});

	public static function posts(settings:GreetingSettings, card:Card):Array<Post> {
		return [];
	}
}
