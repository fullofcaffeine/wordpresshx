package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** Two templates for one file. */
final class TemplateSlotTwice {
	public static final definition = WordPress.theme({
		templates: [Templates.of(Index, ThemeIndex.render), Templates.of(Index, ThemeIndex.render)]
	});
}
