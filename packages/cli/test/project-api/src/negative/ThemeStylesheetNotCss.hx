package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** The stylesheet is a CSS file. */
final class ThemeStylesheetNotCss {
	public static final definition = WordPress.theme({stylesheet: "assets/theme.scss", templates: [Templates.of(Index, ThemeIndex.render)]});
}
