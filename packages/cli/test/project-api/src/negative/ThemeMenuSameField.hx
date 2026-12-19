package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** `footer-menu` and `footerMenu` are both read as the field `footerMenu`. */
final class ThemeMenuSameField {
	public static final definition = WordPress.theme({
		menus: [
			MenuLocations.of("footer-menu", "Footer menu"),
			MenuLocations.of("footerMenu", "Other footer menu")
		],
		templates: [Templates.of(Index, ThemeIndex.render)]
	});
}
