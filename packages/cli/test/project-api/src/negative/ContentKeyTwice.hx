package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentKeyTwice {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(TwiceKeyTask, {name: "ht_task"})]
	});
}
