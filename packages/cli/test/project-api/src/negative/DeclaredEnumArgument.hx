package negative;

import wordpresshx.WordPress;

enum abstract Shade(String) {
	final Light = "light";
	final Dark = "dark";
}

/** A hook argument stays String, Int, or Bool: enum abstracts are admitted in route responses only. */
final class DeclaredEnumArgument {
	public static final shadeChanged:ActionHook<(shade:Shade) -> Void> = Hook.declareAction("hook_tracer_shade_changed");

	public static final definition = WordPress.plugin({
		hooks: [Hook.action(shadeChanged, onShade)]
	});

	public static function onShade(shade:Shade):Void {}
}
