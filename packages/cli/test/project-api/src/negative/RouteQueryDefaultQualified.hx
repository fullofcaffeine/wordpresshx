package negative;

import wordpresshx.WordPress;

/** A qualified constant names the field's own abstract. */
final class RouteQueryDefaultQualified {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/notes", Public, find)]
	});

	public static function find(query:Defaults):NegativeTodo {
		return {id: 1, title: "Todo"};
	}
}

enum abstract Tone(String) {
	final Warm = "warm";
	final Cool = "cool";
}

typedef Defaults = {
	@:default(nowhere.Tone.Warm) final tone:Tone;
}
