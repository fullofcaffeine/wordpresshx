package todo.lab;

import todo.lab.editor.TodoPanel;
import todo.lab.editor.TodoStore;
import wordpresshx.WordPress;

/**
	Todo Data-Store Lab, declared in Haxe: a typed store in WordPress's own
	`@wordpress/data` registry, a subscription that counts its changes, and a
	sidebar of the block editor, for posts, that reads and changes the store.
	The editor script registers the three in this order when it loads. The
	sidebar is `todo-lab-todo-panel`: the plugin slug and the view's class
	name.
**/
final class Site {
	public static final definition = WordPress.plugin({
		name: "Todo Data-Store Lab",
		description: "A block editor sidebar whose state lives in a typed WordPress data store, written in Haxe.",
		editor: [
			Editor.store(TodoStore.store),
			Editor.onLoad(TodoStore.watch),
			Editor.sidebar(TodoPanel.render, {
				title: "Todo data-store lab",
				postTypes: ["post"]
			})
		]
	});
}
