package negative;

import fixture.markup.ThemeSingle;
import wordpresshx.WordPress;

/** A theme without index.php is broken in WordPress. */
final class ThemeWithoutIndex {
	public static final definition = WordPress.theme({templates: [Templates.of(Single, ThemeSingle.render)]});
}
