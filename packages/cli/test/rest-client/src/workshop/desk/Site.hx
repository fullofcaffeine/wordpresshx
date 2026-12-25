package workshop.desk;

import wordpresshx.WordPress;

/** A plugin with one route of each kind that a REST client meets. */
final class Site {
	public static final definition = WordPress.plugin({
		version: "1.2.0",
		routes: [
			Rest.get("/workshops/{id}/sessions", Public, Desk.sessions),
			Rest.post("/workshops/{id}/bookings", UserCan(EditPosts), Desk.book),
			Rest.get("/workshops/{id}", Public, Desk.find),
			// The same path in words: the value is no number, so it has another name.
			Rest.get("/workshops/{slug:[a-z-]+}", Public, Desk.findBySlug),
			Rest.get("/v1.0/files/{path:.+}", Public, Desk.file)
		]
	});
}
