package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.WordPress;

/** An external template in the project, but in no asset root. */
final class TemplateExternalOutsideAssets {
	public static final definition = WordPress.theme({
		templates: [
			Templates.of(Index, ThemeIndex.render),
			Templates.external(Single, "src/templates/single.php")
		]
	});
}
