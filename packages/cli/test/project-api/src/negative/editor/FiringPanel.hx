package negative.editor;

import wordpresshx.WordPress;

/** In the editor package, which compiles to the browser. */
final class FiringPanel {
	static final opened:ActionHook<(postId:Int) -> Void> = Hook.declareAction("hook_tracer_opened");

	public static function open():Void {
		opened.fire(7);
	}
}
