package shop;

import wordpresshx.WordPress;

/**
	A meta panel of a plugin whose slug starts with a digit (`2fa-shop`, which
	the test passes as the project), for a post type with a name of its own
	and meta keys of their own, one of them the keyword `new`.
**/
final class PanelSite {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Ticket, {name: "fa_ticket"})],
		editor: [
			Editor.metaPanel(Ticket, {
				title: "Ticket"
			})
		]
	});
}
