package negative;

import wordpresshx.WordPress;

final class HookActionWithoutArguments {
	public static final definition = WordPress.plugin({hooks: [Hook.action()]});
}
