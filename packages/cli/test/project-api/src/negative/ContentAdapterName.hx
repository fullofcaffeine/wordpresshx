package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentAdapterName {
	public static final definition = WordPress.plugin({
		hooks: [Hook.action(Hooks.init, Tasks.register_post_types)],
		postTypes: [PostTypes.of(Task)]
	});
}
