package negative;

import wordpresshx.WordPress;

final class LifecycleAdapterCollision {
	public static final definition = WordPress.plugin({
		hooks: [Hook.filter(Hooks.theTitle, NegativeTitles.decorate)],
		onActivate: decorate
	});

	public static function decorate():Void {}
}
