package negative;

import wordpresshx.WordPress;

/** An external template outside `templates` adds nothing. */
final class TemplateExternalOutsideTheme {
	public static final template = Templates.external(Single, "assets/templates/single.php");
}
