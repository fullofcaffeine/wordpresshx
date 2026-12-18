package negative;

import fixture.notices.Sync;
import wordpresshx.WordPress;

/** `screens` is an array literal. */
final class NoticeScreensNotList {
	public static final definition = WordPress.plugin({
		notices: [AdminNotice.of(Sync.welcome, {screens: Dashboard})]
	});
}
