package shop;

import shop.Crate;
import shop.editor.Book;
import shop.editor.BookViews;
import shop.editor.CratePlainEditor;
import shop.markup.CrateView;
import wordpresshx.WordPress;

/** A block whose `parent` is a dynamic block whose edit view shows no inner blocks. **/
final class NestedDynamicParent {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Book, {
				title: "Book",
				category: Text,
				parent: [Crate],
				edit: BookViews.edit,
				save: BookViews.save
			}),
			Blocks.dynamicBlock(Crate, {
				title: "Crate",
				category: Widgets,
				edit: CratePlainEditor.edit,
				render: CrateView.plain
			})
		]
	});
}
