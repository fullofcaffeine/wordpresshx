package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** An external template outside the project. */
final class TemplateExternalOutside {
	public static final definition = WordPress.theme({
		templates: [
			Templates.of(Index, ThemeIndex.render),
			Templates.external(Single, "../legacy-theme/single.php")
		]
	});
}
