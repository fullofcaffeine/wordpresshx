package negative;

import wordpresshx.WordPress;

enum abstract Mood(String) from String {
	final Calm = "calm";
	final Busy = "busy";
}

/** The adapter answers 500 for a value that is none of the constants, so an enum abstract that converts from String is refused. */
final class RouteEnumFromUnderlying {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}", Public, show)]
	});

	public static function show(id:Int):{final id:Int; final mood:Mood;} {
		return {id: id, mood: "sleepy"};
	}
}
