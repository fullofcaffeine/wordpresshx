package negative;

import wordpresshx.WordPress;

final class CoreUncontractedKind {
	public static final classes:ActionHook<(classes:String) -> Void> = Hook.declareAction("body_class");

	public static final definition = WordPress.plugin({hooks: [Hook.action(classes, note)]});

	public static function note(classes:String):Void {}
}
