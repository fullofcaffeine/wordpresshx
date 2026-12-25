package negative;

import wordpresshx.WordPress;

final class DeclaredFilteredType {
	public static final price:FilterHook<(amount:Float, post:wordpresshx.api.HookPost) -> Float> = Hook.declareFilter("hook_tracer_price");
}
