package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeMutable;
import wordpresshx.WordPress;

/** A template record is read-only. */
final class TemplateRecordMutable {
	public static final definition = WordPress.theme({templates: [Template.of(Index, ThemeIndex.render), Template.of(Single, ThemeMutable.render)]});
}
