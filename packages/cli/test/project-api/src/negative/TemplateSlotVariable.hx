package negative;

import fixture.markup.ThemeIndex;
import wordpresshx.TemplateSlot;
import wordpresshx.WordPress;

/** The slot names a file, so it is written in place. */
final class TemplateSlotVariable {
	static final home:TemplateSlot = Index;

	public static final definition = WordPress.theme({templates: [Templates.of(home, ThemeIndex.render)]});
}
