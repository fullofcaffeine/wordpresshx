package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentAuthEveryone {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {auth: {estimate: Capability.custom("exist")}})]
	});
}
