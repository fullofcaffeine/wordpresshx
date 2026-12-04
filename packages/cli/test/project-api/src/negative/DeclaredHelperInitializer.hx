package negative;

import wordpresshx.WordPress;

/** The literal is "helper", but the reference names probe_helper; only the hook constructor is read. */
final class DeclaredHelperInitializer {
	public static final probe:FilterHook<(label:String) -> String> = named("helper");

	public static final definition = WordPress.plugin({hooks: [Hook.filter(probe, NegativeTitles.decorate)]});

	static function named(name:String):FilterHook<(label:String) -> String> {
		return @:privateAccess new FilterHook("probe_" + name);
	}
}
