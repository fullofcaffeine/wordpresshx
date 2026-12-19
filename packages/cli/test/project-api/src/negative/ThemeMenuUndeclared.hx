package negative;

import fixture.markup.ThemeColophon;
import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** A record reads a menu location that `menus` does not declare. */
final class ThemeMenuUndeclared {
	public static final definition = WordPress.theme({
		footer: ThemeColophon.render,
		templates: [Templates.of(Index, ThemeIndex.render)]
	});
}
