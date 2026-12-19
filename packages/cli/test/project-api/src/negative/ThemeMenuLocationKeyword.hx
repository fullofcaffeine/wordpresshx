package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** A Haxe keyword cannot be a record field's name. */
final class ThemeMenuLocationKeyword {
	public static final definition = WordPress.theme({
		menus: [MenuLocations.of("default", "Default menu")],
		templates: [Templates.of(Index, ThemeIndex.render)]
	});
}
