package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeSingle;
import wordpresshx.WordPress;

/** `singular.php` comes after `single.php` and `page.php` in WordPress's hierarchy, which are the slots to fill instead. */
final class TemplateSlotSingular {
	public static final definition = WordPress.theme({
		templates: [
			Templates.of(Index, ThemeIndex.render),
			Templates.of(Singular, ThemeSingle.render)
		]
	});
}
