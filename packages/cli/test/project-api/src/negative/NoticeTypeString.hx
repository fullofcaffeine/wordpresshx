package negative;

import fixture.notices.Sync;
import wordpresshx.WordPress;

/** The type is a `NoticeType` constant, not a string. */
final class NoticeTypeString {
	public static final definition = WordPress.plugin({
		notices: [AdminNotice.of(Sync.welcome, {type: "warning"})]
	});
}
