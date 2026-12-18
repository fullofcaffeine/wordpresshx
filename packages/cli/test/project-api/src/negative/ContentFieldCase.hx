package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentFieldCase {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(CaseTask, {name: "ht_task"})]
	});
}
