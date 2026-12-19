package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeSingle;
import wordpresshx.WordPress;

/** A page is a slot of WordPress's hierarchy that the theme API does not have yet: WordPress renders it with index.php. */
final class TemplateSlotUnknown {
	public static final definition = WordPress.theme({templates: [Template.of(Index, ThemeIndex.render), Template.of(Page, ThemeSingle.render)]});
}
