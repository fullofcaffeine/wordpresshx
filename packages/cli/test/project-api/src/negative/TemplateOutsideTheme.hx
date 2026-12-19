package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** A template outside `templates` adds nothing. */
final class TemplateOutsideTheme {
	public static final template = Templates.of(Index, ThemeIndex.render);
}
