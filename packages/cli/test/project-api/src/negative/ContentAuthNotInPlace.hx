package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentAuthNotInPlace {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {auth: {estimate: Tasks.reviewers}})]
	});
}
