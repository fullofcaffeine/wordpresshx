package negative;

import wordpresshx.WordPress;

/** An enum abstract's default is one of its constants. */
final class RouteQueryDefaultNotConstant {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/notes", Public, find)]
	});

	public static function find(query:Toned):NegativeTodo {
		return {id: 1, title: "Todo"};
	}
}

enum abstract Tone(String) {
	final Warm = "warm";
	final Cool = "cool";
}

typedef Toned = {
	@:default(Hot) final tone:Tone;
}
