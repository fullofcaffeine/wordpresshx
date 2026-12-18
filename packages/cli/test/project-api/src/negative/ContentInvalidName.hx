package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentInvalidName {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {name: "Task-Type"})]
	});
}
