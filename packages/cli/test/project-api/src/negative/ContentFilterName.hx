package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentFilterName {
	public static final definition = WordPress.plugin({
		hooks: [Hook.action(Hooks.init, Tasks.meta_rest_unchanged_hook_tracer_task)],
		postTypes: [PostTypes.of(Task, {auth: {estimate: ManageOptions}})]
	});
}
