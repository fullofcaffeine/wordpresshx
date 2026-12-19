package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeNothing;
import wordpresshx.WordPress;

/** A markup function takes at least one value. */
final class TemplateTakesNothing {
	public static final definition = WordPress.theme({
		templates: [
			Templates.of(Index, ThemeIndex.render),
			Templates.of(Single, ThemeNothing.render)
		]
	});
}
