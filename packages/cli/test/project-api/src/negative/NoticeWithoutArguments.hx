package negative;

import wordpresshx.WordPress;

/** A notice without its message function. */
final class NoticeWithoutArguments {
	public static final definition = WordPress.plugin({
		notices: [AdminNotice.of()]
	});
}
