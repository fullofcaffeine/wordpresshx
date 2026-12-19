package shop;

import shop.Crate;
import shop.editor.CrateEditor;
import shop.markup.CrateView;
import wordpresshx.WordPress;

/** A layout on a dynamic block. **/
final class SupportsLayoutDynamic {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.dynamicBlock(Crate, {
				title: "Crate",
				category: Widgets,
				supports: {layout: true},
				edit: CrateEditor.edit,
				render: CrateView.render
			})
		]
	});
}
