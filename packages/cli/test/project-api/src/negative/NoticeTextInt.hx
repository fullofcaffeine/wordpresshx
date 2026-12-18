package negative;

import wordpresshx.WordPress;

/** A message function outside the markup package returns text. */
final class NoticeTextInt {
	public static final definition = WordPress.plugin({
		notices: [AdminNotice.of(pending)]
	});

	public static function pending():Int {
		return 3;
	}
}
