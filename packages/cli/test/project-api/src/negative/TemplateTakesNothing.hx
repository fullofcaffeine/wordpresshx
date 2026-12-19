package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeNothing;
import wordpresshx.WordPress;

/** A markup function takes at least one value. */
final class TemplateTakesNothing {
	public static final definition = WordPress.theme({templates: [Template.of(Index, ThemeIndex.render), Template.of(Single, ThemeNothing.render)]});
}
