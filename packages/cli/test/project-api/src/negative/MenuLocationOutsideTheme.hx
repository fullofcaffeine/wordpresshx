package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** A menu location that is not in the `menus` of `WordPress.theme`. */
final class MenuLocationOutsideTheme {
	public static final definition = WordPress.theme({templates: [Templates.of(Index, ThemeIndex.render)]});

	static final spare = MenuLocations.of("spare", "Spare menu");
}
