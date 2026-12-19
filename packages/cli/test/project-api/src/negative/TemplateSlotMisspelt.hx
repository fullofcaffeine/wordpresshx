package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeSingle;
import wordpresshx.WordPress;

/** A misspelt slot gets the slot it is close to, not the fallback. */
final class TemplateSlotMisspelt {
	public static final definition = WordPress.theme({
		templates: [Templates.of(Index, ThemeIndex.render), Templates.of(Singel, ThemeSingle.render)]
	});
}
