package negative;

import fixture.markup.ThemeColophon;
import fixture.markup.ThemeIndexMenu;
import wordpresshx.WordPress;

/** Only the records of the header, the footer and the 404 template read menu locations. */
final class ThemeMenuInPost {
	public static final definition = WordPress.theme({
		menus: [MenuLocations.of("footer", "Footer menu")],
		footer: ThemeColophon.render,
		templates: [Templates.of(Index, ThemeIndexMenu.render)]
	});
}
