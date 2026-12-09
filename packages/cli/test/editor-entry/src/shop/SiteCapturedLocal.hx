package shop;

import shop.editor.Note;
import shop.editor.NoteViews;
import wordpresshx.WordPress;

/** A migration that reads a local of the code around WordPress.plugin, which the editor entry cannot replay. */
final class SiteCapturedLocal {
	public static final definition = {
		final keep = true;
		WordPress.plugin({
			blocks: [
				Blocks.staticBlock(Note, {
					title: "Note",
					category: Text,
					edit: NoteViews.edit,
					save: NoteViews.save,
					deprecations: [
						Blocks.deprecated(Note, {
							version: "0.9.0",
							save: NoteViews.save,
							migrate: (old:Note) -> keep ? old : old
						})
					]
				})
			]
		});
	};
}
