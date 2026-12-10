package negative;

import wordpresshx.WordPress;

/** `hooks` is read while the macro runs, so it is an array literal, not a value made elsewhere. */
final class HooksNotArray {
	static final registrations = [];

	public static final definition = WordPress.plugin({hooks: registrations});
}
