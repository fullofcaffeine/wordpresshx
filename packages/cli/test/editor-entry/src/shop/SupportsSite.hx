package shop;

import shop.editor.Book;
import shop.editor.BookViews;
import shop.editor.Bookmark;
import shop.editor.BookmarkViews;
import shop.editor.Rack;
import shop.editor.RackViews;
import shop.editor.Shelf;
import shop.editor.ShelfViews;
import shop.editor.Tray;
import shop.editor.TrayViews;
import wordpresshx.WordPress;

/**
	Typed block supports: the flow layout (`true`) and spacing sides and axes
	on the shelf, a flex rack, a constrained book that may switch layouts, a
	grid tray whose blocks sit in an element inside it, and a bookmark with
	spacing only. The values are bare names, which need no import.
**/
final class SupportsSite {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Shelf, {
				title: "Shelf",
				category: Design,
				supports: {layout: true, spacing: {padding: [Top, Bottom], margin: [Vertical], blockGap: true}},
				edit: ShelfViews.edit,
				save: ShelfViews.save
			}),
			Blocks.staticBlock(Rack, {
				title: "Rack",
				category: Design,
				supports: {
					layout: {
						type: Flex,
						flexWrap: NoWrap,
						justifyContent: SpaceBetween,
						verticalAlignment: Center,
						allowOrientation: false
					},
					spacing: {padding: true, margin: [Top, Right, Bottom, Left]}
				},
				edit: RackViews.edit,
				save: RackViews.save
			}),
			Blocks.staticBlock(Book, {
				title: "Book",
				category: Text,
				supports: {
					layout: {
						type: Constrained,
						contentSize: "640px",
						wideSize: "var(--wp--style--global--wide-size)",
						justifyContent: Left,
						allowSwitching: true,
						allowWrap: false
					}
				},
				edit: BookViews.edit,
				save: BookViews.save
			}),
			Blocks.staticBlock(Tray, {
				title: "Tray",
				category: Design,
				supports: {
					layout: {
						type: Grid,
						minimumColumnWidth: "12rem",
						columnCount: 3,
						allowSizingOnChildren: true
					}
				},
				edit: TrayViews.edit,
				save: TrayViews.save
			}),
			Blocks.staticBlock(Bookmark, {
				title: "Bookmark",
				category: Text,
				supports: {spacing: {padding: [Vertical, Horizontal]}},
				edit: BookmarkViews.edit,
				save: BookmarkViews.save
			})
		]
	});
}
