package negative;

import wordpresshx.WordPress;

final class CoreUncontractedKind {
	public static final blockTypes:ActionHook<(allowed:Bool) -> Void> = Hook.declareAction("allowed_block_types");

	public static final definition = WordPress.plugin({hooks: [Hook.action(blockTypes, note)]});

	public static function note(allowed:Bool):Void {}
}
