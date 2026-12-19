package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeSingle;
import wordpresshx.WordPress;

/** `singular.php` comes after `single.php` and `page.php` in WordPress's hierarchy, which are the slots to fill instead. */
final class TemplateSlotSingular {
	public static final definition = WordPress.theme({
		templates: [Template.of(Index, ThemeIndex.render), Template.of(Singular, ThemeSingle.render)]
	});
}
