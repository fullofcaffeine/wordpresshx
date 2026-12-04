package negative;

import wordpresshx.WordPress;

enum abstract Switch(Bool) {
	final On = true;
	final Off = false;
}

/** A response sends an enum abstract over String or Int as its value; one over Bool is refused. */
final class RouteBoolEnumAbstract {
	public static final definition = WordPress.plugin({
		routes: [Rest.get("/todos/{id}", Public, show)]
	});

	public static function show(id:Int):{final id:Int; final power:Switch;} {
		return {id: id, power: On};
	}
}
