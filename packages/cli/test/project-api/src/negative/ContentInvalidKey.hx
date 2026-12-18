package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentInvalidKey {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(DashKeyTask, {name: "ht_task"})]
	});
}
