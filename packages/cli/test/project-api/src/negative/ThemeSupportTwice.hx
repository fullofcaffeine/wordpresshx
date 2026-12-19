package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** One support, listed twice. */
final class ThemeSupportTwice {
	public static final definition = WordPress.theme({
		supports: [CustomLogo, CustomLogo],
		templates: [Templates.of(Index, ThemeIndex.render)]
	});
}
