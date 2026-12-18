package negative;

import negative.content.*;
import wordpresshx.WordPress;

final class ContentAuthUnknownField {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Task, {auth: {estimat: ManageOptions}})]
	});
}
