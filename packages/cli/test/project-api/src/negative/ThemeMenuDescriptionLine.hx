package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** A description of two lines. */
final class ThemeMenuDescriptionLine {
	public static final definition = WordPress.theme({
		menus: [MenuLocations.of("footer", "Footer\nmenu")],
		templates: [Templates.of(Index, ThemeIndex.render)]
	});
}
