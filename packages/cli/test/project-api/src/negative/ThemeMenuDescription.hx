package negative;

import fixture.markup.ThemeColophon;
import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** Appearance > Menus shows the description, and the location's nav is labelled with it. */
final class ThemeMenuDescription {
	public static final definition = WordPress.theme({
		menus: [MenuLocations.of("footer", " Footer menu")],
		footer: ThemeColophon.render,
		templates: [Templates.of(Index, ThemeIndex.render)]
	});
}
