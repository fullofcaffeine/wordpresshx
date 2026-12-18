package shop;

import shop.editor.Note;
import shop.editor.NoteViews;
import shop.editor.PlainRackViews;
import shop.editor.Rack;
import wordpresshx.WordPress;

/** A reference to an attributes class that two blocks share. **/
final class NestedSharedReference {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				edit: PlainRackViews.edit,
				save: PlainRackViews.save
			}),
			Blocks.staticBlock(Rack, {
				title: "Other rack",
				category: Design,
				name: "shop/other-rack",
				edit: PlainRackViews.edit,
				save: PlainRackViews.save
			}),
			Blocks.staticBlock(Note, {
				title: "Note",
				category: Text,
				parent: [Rack],
				edit: NoteViews.edit,
				save: NoteViews.save
			})
		]
	});
}
