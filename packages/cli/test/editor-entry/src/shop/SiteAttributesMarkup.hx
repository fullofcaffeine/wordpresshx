package shop;

import shop.editor.NoteViews;
import shop.markup.Badge;
import wordpresshx.WordPress;

/** The editor compile reads every block's attributes, so the class cannot be server markup. */
final class SiteAttributesMarkup {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Badge, {
				title: "Badge",
				category: Text,
				edit: NoteViews.edit,
				save: NoteViews.save
			})
		]
	});
}
