package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** A namespace without a name to correct: the fix is the theme's default, not the plugin's. */
final class ThemeNamespaceEmpty {
	public static final definition = WordPress.theme({namespace: "", templates: [Templates.of(Index, ThemeIndex.render)]});
}
