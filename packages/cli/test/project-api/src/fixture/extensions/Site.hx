package fixture.extensions;

import fixture.editor.Board;
import fixture.editor.Readiness;
import wordpresshx.WordPress;

/**
	Positive tracer: editor entries without a block. A store, a function the
	editor script calls when it loads, a sidebar named after its view's class,
	and a second sidebar of the same class under a name of its own. The editor
	package is stubs in this compile.
**/
final class Site {
	public static final definition = WordPress.plugin({
		editor: [
			Editor.store(Board.store),
			Editor.onLoad(Board.watch),
			Editor.sidebar(Readiness.render, {title: "Readiness", postTypes: ["post", "page"]}),
			Editor.sidebar(Readiness.compact, {title: "Compact readiness", name: "hook-tracer-compact"})
		]
	});
}
