package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentNullableField {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(NullTask, {name: "ht_task"})]
	});
}
