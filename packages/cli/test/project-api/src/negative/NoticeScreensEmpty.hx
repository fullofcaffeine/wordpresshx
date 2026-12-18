package negative;

import fixture.notices.Sync;
import wordpresshx.WordPress;

/** A notice with no screen would never show. */
final class NoticeScreensEmpty {
	public static final definition = WordPress.plugin({
		notices: [AdminNotice.of(Sync.welcome, {screens: []})]
	});
}
