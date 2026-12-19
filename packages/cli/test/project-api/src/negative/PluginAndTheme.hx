package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** One project, one deployable. */
final class PluginAndTheme {
	public static final plugin = WordPress.plugin();
	public static final theme = WordPress.theme({templates: [Templates.of(Index, ThemeIndex.render)]});
}
