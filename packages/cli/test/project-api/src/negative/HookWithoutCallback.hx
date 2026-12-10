package negative;

import wordpresshx.WordPress;

final class HookWithoutCallback {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle)]});
}
