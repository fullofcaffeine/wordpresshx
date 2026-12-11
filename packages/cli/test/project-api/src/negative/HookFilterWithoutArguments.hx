package negative;

import wordpresshx.WordPress;

final class HookFilterWithoutArguments {
	public static final definition = WordPress.plugin({hooks: [Hook.filter()]});
}
