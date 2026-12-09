package typed.news;

import typed.news.editor.Note;
import typed.news.editor.NoteViews;
import wordpresshx.WordPress;

/** One typed static block, declared with the plugin. */
final class Site {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Note, {
				title: "Typed note",
				category: Text,
				description: "A short note written in Haxe.",
				icon: "edit",
				keywords: ["note"],
				version: "1.0.0",
				supports: {
					html: false
				},
				edit: NoteViews.edit,
				save: NoteViews.save
			})
		]
	});
}
