package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeTypoHeader;
import wordpresshx.WordPress;

/** A misspelt field of a declared menu location is a typo to rename, not a location to declare. */
final class ThemeMenuTypo {
	public static final definition = WordPress.theme({
		menus: [MenuLocations.of("primary", "Primary menu")],
		header: ThemeTypoHeader.render,
		templates: [Templates.of(Index, ThemeIndex.render)]
	});
}
