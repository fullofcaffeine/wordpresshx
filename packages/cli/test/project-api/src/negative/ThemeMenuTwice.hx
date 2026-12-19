package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** One location, declared twice. */
final class ThemeMenuTwice {
	public static final definition = WordPress.theme({
		menus: [
			MenuLocations.of("primary", "Primary menu"),
			MenuLocations.of("primary", "Main menu")
		],
		templates: [Templates.of(Index, ThemeIndex.render)]
	});
}
