package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentAuthRefused {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {auth: {estimate: Capability.custom("edit_post")}})]
	});
}
