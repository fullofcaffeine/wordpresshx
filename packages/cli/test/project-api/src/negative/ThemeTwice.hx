package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** One theme per project. */
final class ThemeTwice {
	public static final first = WordPress.theme({templates: [Template.of(Index, ThemeIndex.render)]});
	public static final second = WordPress.theme({templates: [Template.of(Index, ThemeIndex.render)]});
}
