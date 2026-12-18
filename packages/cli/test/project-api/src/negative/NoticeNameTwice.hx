package negative;

import wordpresshx.WordPress;

/** `quotaExceeded` and `quota_exceeded` give one HTML id. */
final class NoticeNameTwice {
	public static final definition = WordPress.plugin({
		notices: [
			AdminNotice.of(fixture.notices.Sync.quota_exceeded),
			AdminNotice.of(quotaExceeded)
		]
	});

	public static function quotaExceeded():String {
		return "";
	}
}
