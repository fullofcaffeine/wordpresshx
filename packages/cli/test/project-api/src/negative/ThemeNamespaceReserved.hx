package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** A theme's namespace follows the rules of a plugin's: `List` is a PHP keyword. */
final class ThemeNamespaceReserved {
	public static final definition = WordPress.theme({namespace: "Quiet\\List", templates: [Templates.of(Index, ThemeIndex.render)]});
}
