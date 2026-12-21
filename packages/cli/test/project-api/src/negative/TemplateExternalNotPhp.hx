package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** An external template is a PHP file. */
final class TemplateExternalNotPhp {
	public static final definition = WordPress.theme({
		templates: [
			Templates.of(Index, ThemeIndex.render),
			Templates.external(Single, "assets/templates/single.html")
		]
	});
}
