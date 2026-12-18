package fixture.rest;

import wordpresshx.WordPress;

/**
	Positive tracer: fifteen REST routes (four write routes share paths with
	read routes, three routes take query values) and one hook, in the plugin's
	REST namespace.
**/
final class Site {
	public static final definition = WordPress.plugin({
		updateUri: "https://updates.example.com/hook-tracer/",
		restNamespace: "todo/v1",
		routes: [
			Rest.get("/todos/{id}", UserCan(EditPosts), Todos.show),
			Rest.get("/greetings/{name:[\\w-]+}/{times}", Public, Todos.greet),
			Rest.get("/todos/{id}/found", UserCan(Capability.custom("manage_todos")), Todos.find),
			Rest.get("/labels/{label}/v1.0", Permission.Public, Todos.label),
			Rest.get("/todos", Public, Todos.all),
			Rest.get("/board", Public, Todos.board),
			Rest.get("/scored", Public, Todos.scored),
			Rest.get("/ranked", Public, Todos.ranked),
			Rest.get("/box", Public, Todos.box),
			Rest.get("/named", Public, Todos.named),
			Rest.post("/todos", UserCan(EditPosts), Todos.create),
			Rest.put("/todos/{id}", UserCan(EditPosts), Todos.replace),
			Rest.patch("/todos/{id}", UserCan(EditPosts), Todos.update),
			Rest.delete("/todos/{id}", UserCan(EditPosts), Todos.remove),
			Rest.get("/search", Public, Todos.search)
		],
		hooks: [Hook.action(Hooks.restApiInit, onRestApiInit)]
	});

	public static function onRestApiInit():Void {}
}
