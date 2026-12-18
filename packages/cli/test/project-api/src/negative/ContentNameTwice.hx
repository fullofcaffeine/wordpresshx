package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentNameTwice {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {name: "ht_job"}), PostTypes.of(Job, {name: "ht_job"})]
	});
}
