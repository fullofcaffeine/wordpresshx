package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeTypo;
import wordpresshx.WordPress;

/** A misspelt post field. */
final class TemplateFieldUnknown {
	public static final definition = WordPress.theme({templates: [Template.of(Index, ThemeIndex.render), Template.of(Single, ThemeTypo.render)]});
}
