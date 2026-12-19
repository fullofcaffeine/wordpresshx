package shop;

import shop.editor.ErrandControls;
import wordpresshx.WordPress;

/** The `Int` field `minutes` given the control of a `String`. */
final class ControlsTypeSite {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Errand)],
		editor: [
			Editor.metaPanel(Errand, {title: "Errand", controls: {minutes: ErrandControls.place}})
		]
	});
}
