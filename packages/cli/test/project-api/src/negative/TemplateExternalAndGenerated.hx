package negative;

import fixture.markup.ThemeIndex;
import fixture.markup.ThemeSingle;
import wordpresshx.WordPress;

/** One slot, generated and external. */
final class TemplateExternalAndGenerated {
	public static final definition = WordPress.theme({
		templates: [
			Templates.of(Index, ThemeIndex.render),
			Templates.of(Single, ThemeSingle.render),
			Templates.external(Single, "assets/templates/single.php")
		]
	});
}
