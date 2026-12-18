package negative;

import fixture.notices.Sync;
import wordpresshx.WordPress;

/** WordPress has four notice types. */
final class NoticeUnknownType {
	public static final definition = WordPress.plugin({
		notices: [AdminNotice.of(Sync.welcome, {type: Critical})]
	});
}
