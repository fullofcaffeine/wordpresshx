package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeSingle;
import wordpresshx.WordPress;

/** A misspelt slot gets the slot it is close to, not the fallback. */
final class TemplateSlotMisspelt {
	public static final definition = WordPress.theme({
		templates: [Template.of(Index, ThemeIndex.render), Template.of(Singel, ThemeSingle.render)]
	});
}
