package negative;

import wordpresshx.WordPress;

/** The function's name gives the notice its HTML id, so it needs a letter or digit. */
final class NoticeNameless {
	public static final definition = WordPress.plugin({
		notices: [AdminNotice.of(_)]
	});

	public static function _():String {
		return "";
	}
}
