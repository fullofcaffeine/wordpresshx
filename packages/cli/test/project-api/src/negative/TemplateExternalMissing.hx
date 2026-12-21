package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** An external template names a file that is not there. */
final class TemplateExternalMissing {
	public static final definition = WordPress.theme({
		templates: [
			Templates.of(Index, ThemeIndex.render),
			Templates.external(Single, "assets/templates/missing.php")
		]
	});
}
