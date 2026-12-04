package negative;

import wordpresshx.WordPress;

enum abstract Shade(String) {
	final Light = "light";
	final Dark = "dark";
}

/** Enum abstracts are admitted in responses only: a path value stays Int or String. */
final class RouteEnumParameter {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/shades/{shade}", Public, show)]
	});

	public static function show(shade:Shade):{final shade:Shade;} {
		return {shade: shade};
	}
}
