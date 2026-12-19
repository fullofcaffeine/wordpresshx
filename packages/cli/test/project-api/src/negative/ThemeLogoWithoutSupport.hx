package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeMasthead;
import wordpresshx.WordPress;

/** The custom logo exists only with the theme support `CustomLogo`. */
final class ThemeLogoWithoutSupport {
	public static final definition = WordPress.theme({
		menus: [MenuLocations.of("primary", "Primary menu")],
		header: ThemeMasthead.render,
		templates: [Templates.of(Index, ThemeIndex.render)]
	});
}
