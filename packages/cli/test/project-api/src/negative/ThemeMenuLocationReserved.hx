package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** A location may not take the name of a site value that a record reads. */
final class ThemeMenuLocationReserved {
	public static final definition = WordPress.theme({
		menus: [MenuLocations.of("homeUrl", "Home menu")],
		templates: [Templates.of(Index, ThemeIndex.render)]
	});
}
