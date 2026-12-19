package shop;

import shop.editor.Tray;
import shop.editor.TrayBareViews;
import wordpresshx.WordPress;

/** A layout on a block whose save view writes its blocks in an element without a class. **/
final class SupportsLayoutNoClass {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Tray, {
				title: "Tray",
				category: Design,
				supports: {layout: true},
				edit: TrayBareViews.edit,
				save: TrayBareViews.save
			})
		]
	});
}
