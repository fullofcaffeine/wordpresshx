package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** A location named after a post's value would turn that value into a menu. */
final class ThemeMenuLocationValueName {
	public static final definition = WordPress.theme({
		menus: [MenuLocations.of("comments", "Comments")],
		templates: [Templates.of(Index, ThemeIndex.render)]
	});
}
