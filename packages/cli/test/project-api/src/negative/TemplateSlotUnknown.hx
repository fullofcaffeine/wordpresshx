package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeSingle;
import wordpresshx.WordPress;

/** `home.php`, the posts page, is a file of WordPress's hierarchy that the theme API has no slot for: WordPress renders it with index.php. */
final class TemplateSlotUnknown {
	public static final definition = WordPress.theme({templates: [Templates.of(Index, ThemeIndex.render), Templates.of(Home, ThemeSingle.render)]});
}
