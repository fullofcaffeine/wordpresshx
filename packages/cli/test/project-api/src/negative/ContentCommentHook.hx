package negative;

import negative.content.Task;
import wordpresshx.WordPress;

final class ContentCommentHook {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {name: "comment"})]
	});
}
