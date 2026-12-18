package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentFieldType {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(RatioTask, {name: "ht_task"})]
	});
}
