package negative;

import wordpresshx.WordPress;

/** Nothing gives the parameter a type: the generated PHP needs one for each parameter. */
final class CallbackUntypedParameter {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, decorate)]});

	public static function decorate(title):String {
		return "fixed";
	}
}
