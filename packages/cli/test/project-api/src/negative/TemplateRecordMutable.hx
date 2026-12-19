package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeMutable;
import wordpresshx.WordPress;

/** A template record is read-only. */
final class TemplateRecordMutable {
	public static final definition = WordPress.theme({
		templates: [
			Templates.of(Index, ThemeIndex.render),
			Templates.of(Single, ThemeMutable.render)
		]
	});
}
