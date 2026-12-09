package negative;

import wordpresshx.WordPress;

enum abstract Tone(String) {
	final Plain = "plain";
	final Bold = "bo" + "ld";
}

/** The adapter compares each value with the constants, which the build reads as literals. */
final class RouteEnumComputedConstant {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}", Public, show)]
	});

	public static function show(id:Int):{final id:Int; final tone:Tone;} {
		return {id: id, tone: Plain};
	}
}
