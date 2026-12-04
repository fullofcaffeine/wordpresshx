package negative;

import wordpresshx.WordPress;

final class DeclaredArgumentType {
	public static final price:FilterHook<(html:String, amount:Float) -> String> = Hook.declareFilter("hook_tracer_price");

	public static final definition = WordPress.plugin({hooks: [Hook.filter(price, NegativeTitles.decorate)]});
}
