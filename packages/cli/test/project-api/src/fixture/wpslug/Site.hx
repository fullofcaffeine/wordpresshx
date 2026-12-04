package fixture.wpslug;

import wordpresshx.WordPress;

/**
	Positive tracer, compiled as the plugin wp-probe: a wp- slug keeps the
	default namespace wp-probe/v1. A literal route comes before a template
	that would match it, and a value's pattern may hold a lookbehind.
**/
final class Site {
	public static final definition = WordPress.plugin({
		routes: [
			Rest.get("/todos/latest", Public, Todos.latest),
			Rest.get("/todos/{id}", Public, Todos.show),
			Rest.get("/codes/{code:(?<![0-9])[a-z]+}", Public, Todos.code)
		]
	});
}
