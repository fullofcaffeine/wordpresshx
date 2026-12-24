package shop;

import shop.editor.ErrandControls;
import wordpresshx.WordPress;

/** The field `size`, a closed set, given the control of a `String`, which could set any word. */
final class ControlsSetSite {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Errand)],
		editor: [
			Editor.metaPanel(Errand, {title: "Errand", controls: {size: ErrandControls.place}})
		]
	});
}
