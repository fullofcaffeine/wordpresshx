package negative;

import wordpresshx.WordPress;

/** The adapter's own mismatch report fires doing_it_wrong_run, so a callback on it would report into itself. */
final class DeclaredUndeclarable {
	public static final wrong:ActionHook<(functionName:String) -> Void> = Hook.declareAction("doing_it_wrong_run");

	public static final definition = WordPress.plugin({hooks: [Hook.action(wrong, note)]});

	public static function note(functionName:String):Void {}
}
