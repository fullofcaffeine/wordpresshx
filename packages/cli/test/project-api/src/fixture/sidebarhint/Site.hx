package fixture.sidebarhint;

import fixture.editor.Readiness;
import wordpresshx.WordPress;

/**
	A sidebar that names the plugin's own post type in quotes, which still
	compiles, with a warning that suggests the class; a name of another
	plugin's post type gets none.
**/
final class Site {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task)],
		editor: [
			Editor.sidebar(Readiness.render, {title: "Readiness", postTypes: ["hook_tracer_task", "shop_order"]})
		]
	});
}
