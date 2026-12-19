package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** `custom-header` is a theme support that this API does not have. */
final class ThemeSupportUnknown {
	public static final definition = WordPress.theme({
		supports: [CustomHeader],
		templates: [Templates.of(Index, ThemeIndex.render)]
	});
}
