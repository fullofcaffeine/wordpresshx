package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** A menu location that no header, footer or 404 function reads: no page would show its menu. */
final class ThemeMenuUnread {
	public static final definition = WordPress.theme({
		menus: [MenuLocations.of("primary", "Primary menu")],
		templates: [Templates.of(Index, ThemeIndex.render)]
	});
}
