package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeMenuText;
import wordpresshx.WordPress;

/** A menu is HTML that WordPress rendered, not text. */
final class ThemeMenuFieldType {
	public static final definition = WordPress.theme({
		menus: [MenuLocations.of("primary", "Primary menu")],
		header: ThemeMenuText.render,
		templates: [Templates.of(Index, ThemeIndex.render)]
	});
}
