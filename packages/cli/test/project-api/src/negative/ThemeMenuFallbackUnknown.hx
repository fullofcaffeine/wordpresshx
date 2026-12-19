package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** A fallback that is not a `MenuFallback` constructor. */
final class ThemeMenuFallbackUnknown {
	public static final definition = WordPress.theme({
		menus: [MenuLocations.of("primary", "Primary menu", {fallback: Pages})],
		templates: [Templates.of(Index, ThemeIndex.render)]
	});
}
