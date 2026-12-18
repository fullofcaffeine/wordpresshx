package shop;

import shop.CoreDefaults;
import shop.Image;
import shop.editor.Book;
import shop.editor.BookViews;
import shop.editor.Bookmark;
import shop.editor.BookmarkViews;
import shop.editor.Rack;
import shop.editor.RackViews;
import shop.editor.Shelf;
import shop.editor.ShelfViews;
import wordpresshx.WordPress;

/**
	Blocks that hold blocks. `Book` names `Shelf`, declared after it, or
	`shop/legacy-shelf`, a block of another plugin in the same namespace, as
	its `parent`; `Bookmark` names `Shelf`, or another plugin's product
	collection, as its `ancestor`; `Shelf` admits only books, and `Rack` only
	WordPress's paragraph, heading, image and list blocks and another
	plugin's product image: `Image` names `core/image`, although the class
	`shop.Image` is imported, because no block of the plugin has that class,
	and `CoreDefaults.LIST` is a `static final` that holds `core/list`.
**/
final class NestedSite {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Book, {
				title: "Book",
				category: Text,
				parent: [Shelf, ForeignBlock.named("shop/legacy-shelf")],
				edit: BookViews.edit,
				save: BookViews.save
			}),
			Blocks.staticBlock(Bookmark, {
				title: "Bookmark",
				category: Text,
				ancestor: [Shelf, ForeignBlock.named("woocommerce/product-collection")],
				edit: BookmarkViews.edit,
				save: BookmarkViews.save
			}),
			Blocks.staticBlock(Shelf, {
				title: "Shelf",
				category: Design,
				allowedBlocks: [Book],
				edit: ShelfViews.edit,
				save: ShelfViews.save
			}),
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				allowedBlocks: [
					Paragraph,
					CoreBlock.Heading,
					Image,
					CoreDefaults.LIST,
					ForeignBlock.named("woocommerce/product-image")
				],
				edit: RackViews.edit,
				save: RackViews.save
			})
		]
	});
}
