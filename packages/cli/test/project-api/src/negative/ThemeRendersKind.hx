package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeSingle;
import wordpresshx.WordPress;

/** The markup compile checks each template function against the theme plan, which a project macro could rewrite: here `Index` given one post. */
final class ThemeRendersKind {
	public static final definition = WordPress.theme({templates: [Templates.of(Index, ThemeIndex.render), Templates.of(Single, ThemeSingle.render)]});
}
