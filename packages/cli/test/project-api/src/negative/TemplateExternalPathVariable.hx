package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** The path of an external template is a string literal. */
final class TemplateExternalPathVariable {
	static inline final PATH = "assets/templates/single.php";

	public static final definition = WordPress.theme({templates: [Templates.of(Index, ThemeIndex.render), Templates.external(Single, PATH)]});
}
