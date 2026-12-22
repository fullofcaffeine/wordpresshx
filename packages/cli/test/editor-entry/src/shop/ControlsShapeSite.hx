package shop;

import shop.editor.ErrandControls;
import wordpresshx.WordPress;

/** A control that takes no argument, so it cannot receive the field's `MetaControl`. */
final class ControlsShapeSite {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Errand)],
		editor: [
			Editor.metaPanel(Errand, {title: "Errand", controls: {place: ErrandControls.label}})
		]
	});
}
