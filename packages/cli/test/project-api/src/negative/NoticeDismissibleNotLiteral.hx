package negative;

import fixture.notices.Sync;
import wordpresshx.WordPress;

/** `dismissible` is the literal `true` or `false`. */
final class NoticeDismissibleNotLiteral {
	static inline final DISMISSIBLE = true;

	public static final definition = WordPress.plugin({
		notices: [AdminNotice.of(Sync.welcome, {dismissible: DISMISSIBLE})]
	});
}
