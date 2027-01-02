package shop;

import shop.Errand as Chore;
import shop.Ticket as Errand;
import shop.editor.ErrandControls;
import wordpresshx.WordPress;

/**
	A meta panel with controls of the author: the place and the minutes in
	components of their own, `archived` hidden, and `urgent` and `size`, which
	`controls` leaves out, with the panel's own toggle and list.
	The qualified shop.Errand panel must get the label of Chore, even
	though the other declaration uses Errand as an alias for Ticket.
**/
final class ControlsSite {
	public static final definition = WordPress.plugin({
		postTypes: [
			PostTypes.of(Chore, {singular: "Local errand"}),
			PostTypes.of(Errand, {singular: "Support ticket"})
		],
		editor: [
			Editor.metaPanel(shop.Errand, {
				controls: {place: ErrandControls.place, minutes: ErrandControls.minutes, archived: Hidden}
			})
		]
	});
}
