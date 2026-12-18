package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentListedTwice {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task), PostTypes.of(Task)]
	});
}
