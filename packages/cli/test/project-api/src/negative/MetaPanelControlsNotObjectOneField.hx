package negative;

import negative.content.*;
import wordpresshx.WordPress;

/** `controls` that is no object literal, for a class with one field: hiding it would leave the panel empty. */
final class MetaPanelControlsNotObjectOneField {
	public static final definition = WordPress.plugin({
		postTypes: [PostTypes.of(Memo)],
		editor: [Editor.metaPanel(Memo, {title: "Memo", controls: Hidden})]
	});
}
