package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** The path names the stylesheet with its exact letter case, which Linux requires and macOS does not. */
final class ThemeStylesheetCase {
	public static final definition = WordPress.theme({stylesheet: "assets/Theme.css", templates: [Templates.of(Index, ThemeIndex.render)]});
}
