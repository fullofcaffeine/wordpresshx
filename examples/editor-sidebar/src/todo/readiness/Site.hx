package todo.readiness;

import todo.readiness.editor.Runway;
import wordpresshx.WordPress;

/**
	Todo Studio Readiness, declared in Haxe: one sidebar of the block editor,
	for posts. wphx derives the plugin header, the editor script, and the PHP
	that registers the script and loads it in the block editor from this
	declaration and the view it names. The sidebar is
	`todo-readiness-runway`: the plugin slug and the view's class name.
**/
final class Site {
	public static final definition = WordPress.plugin({
		name: "Todo Studio Readiness",
		description: "A publishing-readiness sidebar for the block editor, written in Haxe.",
		editor: [
			Editor.sidebar(Runway.render, {
				title: "Todo Studio readiness",
				postTypes: ["post"]
			})
		]
	});
}
