package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentAuthNotObject {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {auth: ManageOptions})]
	});
}
