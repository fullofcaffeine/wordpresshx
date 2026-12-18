package negative;

import fixture.notices.Sync;
import wordpresshx.WordPress;

/** A screen is named by its constant or settings class, never by a string. */
final class NoticeScreenString {
	public static final definition = WordPress.plugin({
		notices: [AdminNotice.of(Sync.welcome, {screens: ["dashboard"]})]
	});
}
