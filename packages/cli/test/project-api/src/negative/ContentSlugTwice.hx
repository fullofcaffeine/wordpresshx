package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentSlugTwice {
	public static final definition = WordPress.plugin({
		postTypes: [
			PostTypes.of(Task),
			PostTypes.of(negative.content.other.Task, {name: "ht_other_task"})
		]
	});
}
