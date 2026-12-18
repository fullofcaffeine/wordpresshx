package negative;

import wordpresshx.WordPress;

/** A string, which could hold raw HTML, is not a message: a notice takes a function that returns text or server HXX. */
final class NoticeMessageString {
	public static final definition = WordPress.plugin({
		notices: [AdminNotice.of("<strong>Saved</strong>")]
	});
}
