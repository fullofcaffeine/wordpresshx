package shop;

import shop.editor.UnadmittedControls;
import wordpresshx.WordPress;

/** A control that renders a component that the editor profile does not admit. */
final class ControlsUnadmittedSite {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Errand)],
		editor: [
			Editor.metaPanel(Errand, {title: "Errand", controls: {minutes: UnadmittedControls.minutes}})
		]
	});
}
