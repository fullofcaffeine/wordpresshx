package shop;

import shop.editor.Tray;
import shop.editor.TrayOwnClassViews;
import wordpresshx.WordPress;

/** A layout on a block whose blocks sit in an element whose class the block's own class contains. **/
final class SupportsLayoutOwnClass {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(Tray, {
				title: "Tray",
				category: Design,
				supports: {layout: true},
				edit: TrayOwnClassViews.edit,
				save: TrayOwnClassViews.save
			})
		]
	});
}
