package shop;

import shop.editor.ErrandControls;
import wordpresshx.WordPress;

/**
	A meta panel with controls of the author: the place and the minutes in
	components of their own, `archived` hidden, and `urgent` and `size`, which
	`controls` leaves out, with the panel's own toggle and list.
**/
final class ControlsSite {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Errand)],
		editor: [
			Editor.metaPanel(Errand, {
				title: "Errand",
				controls: {place: ErrandControls.place, minutes: ErrandControls.minutes, archived: Hidden}
			})
		]
	});
}
