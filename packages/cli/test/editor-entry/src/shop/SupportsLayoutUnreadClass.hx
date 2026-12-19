package shop;

import shop.editor.Tray;
import shop.editor.TrayUnreadViews;
import wordpresshx.WordPress;

/** A layout on a block whose save view passes props that the compiler cannot read. **/
final class SupportsLayoutUnreadClass {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Tray, {
				title: "Tray",
				category: Design,
				supports: {layout: true},
				edit: TrayUnreadViews.edit,
				save: TrayUnreadViews.save
			})
		]
	});
}
