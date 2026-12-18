package shop;

import shop.Banner;
import shop.Crate;
import shop.editor.BannerEditor;
import shop.editor.Book;
import shop.editor.BookViews;
import shop.editor.Bookmark;
import shop.editor.BookmarkViews;
import shop.editor.CrateEditor;
import shop.editor.CrateRackViews;
import shop.editor.Rack;
import shop.markup.BannerView;
import shop.markup.CrateView;
import wordpresshx.WordPress;

/**
	A dynamic crate that shows inner blocks and whose render function takes
	them: a book's `parent`, a bookmark's `ancestor`, and, in a rack's
	template, given a book of its own. The banner's render function takes no
	`BlockContent`, and its edit view shows no inner blocks, which is valid.
**/
final class NestedDynamicContent {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Book, {
				title: "Book",
				category: Text,
				parent: [Crate],
				edit: BookViews.edit,
				save: BookViews.save
			}),
			Blocks.staticBlock(Bookmark, {
				title: "Bookmark",
				category: Text,
				ancestor: [Crate],
				edit: BookmarkViews.edit,
				save: BookmarkViews.save
			}),
			Blocks.dynamicBlock(Crate, {
				title: "Crate",
				category: Widgets,
				edit: CrateEditor.edit,
				render: CrateView.render
			}),
			Blocks.dynamicBlock(Banner, {
				title: "Banner",
				category: Widgets,
				edit: BannerEditor.edit,
				render: BannerView.render
			}),
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				edit: CrateRackViews.edit,
				save: CrateRackViews.save
			})
		]
	});
}
