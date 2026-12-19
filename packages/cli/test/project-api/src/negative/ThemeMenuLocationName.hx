package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** A location is read as a record field, so its name is one. */
final class ThemeMenuLocationName {
	public static final definition = WordPress.theme({
		menus: [MenuLocations.of("main-menu", "Main menu")],
		templates: [Templates.of(Index, ThemeIndex.render)]
	});
}
