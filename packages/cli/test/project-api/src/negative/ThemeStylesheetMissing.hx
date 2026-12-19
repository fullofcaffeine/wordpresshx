package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** The stylesheet is a file of the project. */
final class ThemeStylesheetMissing {
	public static final definition = WordPress.theme({stylesheet: "assets/missing.css", templates: [Templates.of(Index, ThemeIndex.render)]});
}
