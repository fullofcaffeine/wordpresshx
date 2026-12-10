package negative;

import wordpresshx.WordPress;

final class HookWithoutCallbackPriority {
	public static final definition = WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, null, Priority.Late)]});
}
