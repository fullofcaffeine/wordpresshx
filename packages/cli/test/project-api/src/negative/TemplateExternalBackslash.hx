package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** A path from the project root separates its folders with `/`, as on every system. */
final class TemplateExternalBackslash {
	public static final definition = WordPress.theme({
		templates: [
			Templates.of(Index, ThemeIndex.render),
			Templates.external(Single, "assets\\templates\\single.php")
		]
	});
}
