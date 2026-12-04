package negative;

import wordpresshx.WordPress;

/** A hook reference made without Hook.declareFilter gets the same checks when it is registered. */
final class DeclaredBypass {
	public static final price:FilterHook<(html:String, amount:Float) -> String> = @:privateAccess new FilterHook("hook_tracer_price");

	public static final definition = WordPress.plugin({hooks: [Hook.filter(price, NegativeTitles.decorate)]});
}
