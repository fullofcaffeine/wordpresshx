package shop;

import shop.editor.Note;
import shop.editor.NoteViews;
import shop.editor.Rack;
import shop.editor.TemplateChildrenViews;
import wordpresshx.WordPress;

/** A template that gives inner blocks to a block that shows none. **/
final class NestedChildrenPlain {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Note, {
				title: "Note",
				category: Text,
				edit: NoteViews.edit,
				save: NoteViews.save
			}),
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				edit: TemplateChildrenViews.edit,
				save: TemplateChildrenViews.save
			})
		]
	});
}
