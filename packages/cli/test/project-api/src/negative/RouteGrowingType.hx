package negative;

import wordpresshx.WordPress;

/** Each level holds the next with one more Array, so the answer never repeats a type and never ends. */
typedef Grow<X> = {
	final value:X;
	final next:Array<Grow<Array<X>>>;
}

final class RouteGrowingType {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/grow", Public, grow)]
	});

	public static function grow():Grow<Int> {
		return {value: 1, next: []};
	}
}
