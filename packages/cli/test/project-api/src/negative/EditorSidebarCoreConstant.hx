package negative;

import fixture.editor.Readiness;
import wordpresshx.CorePostType;
import wordpresshx.WordPress;

/** A sidebar for core's pages through an inline constant, which the editor script cannot read. */
final class EditorSidebarCoreConstant {
	static inline final PAGES:CorePostType = Page;

	public static final definition = WordPress.plugin({
		editor: [Editor.sidebar(Readiness.render, {title: "Readiness", postTypes: [PAGES]})]
	});
}
