package shop;

import shop.editor.BannerEditor;
import shop.editor.Note;
import shop.editor.NoteViews;
import shop.markup.BannerView;
import shop.server.Orders;
import wordpresshx.WordPress;

/**
	The editor compile reads only `blocks`: the hook, which names a server
	class of a sub-package that uses wordpresshx.api and PHP-only code, is
	never typed here, and the markup package is stubs.
**/
final class Site {
	public static final definition = WordPress.plugin({
		hooks: [Hook.action(Hooks.init, Orders.sync)],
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
		]
	});
}
