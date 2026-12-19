package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeTypo;
import wordpresshx.WordPress;

/** A misspelt post field. */
final class TemplateFieldUnknown {
	public static final definition = WordPress.theme({templates: [Templates.of(Index, ThemeIndex.render), Templates.of(Single, ThemeTypo.render)]});
}
