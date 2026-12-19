package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** Two templates for one file. */
final class TemplateSlotTwice {
	public static final definition = WordPress.theme({
		templates: [Template.of(Index, ThemeIndex.render), Template.of(Index, ThemeIndex.render)]
	});
}
