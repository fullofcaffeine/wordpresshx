package shop;

import shop.editor.BannerEditor;
import shop.editor.Counter;
import shop.editor.Note;
import shop.editor.NoteViews;
import shop.editor.Panel;
import shop.markup.BannerView;
import shop.server.Orders;
import wordpresshx.WordPress;

/**
	The editor compile reads only `blocks` and `editor`: the hook, which names a server
	class of a sub-package that uses wordpresshx.api and PHP-only code, is
	never typed here, and the markup package is stubs. The sidebar names its
	post types as core's `Post` and the plugin's `Product`, whose name the
	editor compile reads from `postTypes` as written.
**/
final class Site {
	public static final definition = WordPress.plugin({
		hooks: [
			Hook.action(Hooks.init, Orders.sync),
			Hook.action(PostTypes.saved(Product), Orders.productSaved)
		],
		postTypes: [PostTypes.of(Product)],
		taxonomies: [
			Taxonomies.of(Brand, {
				postTypes: [Product, Post]
			})
		],
		blocks: [
			Blocks.dynamicBlock(Banner, {
				title: "Banner",
				category: Widgets,
				edit: BannerEditor.edit,
				render: BannerView.render
			}),
			Blocks.staticBlock(Note, {
				title: "Note",
				category: Text,
				edit: NoteViews.edit,
				save: NoteViews.save
			})
		],
		editor: [
			Editor.store(Counter.store),
			Editor.onLoad(Counter.watch),
			Editor.sidebar(Panel.render, {title: "Shop panel", postTypes: [Post, Product]})
		]
	});
}
