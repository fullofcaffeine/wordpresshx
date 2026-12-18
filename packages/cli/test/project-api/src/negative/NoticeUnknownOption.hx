package negative;

import fixture.notices.Sync;
import wordpresshx.WordPress;

/** A misspelled option. */
final class NoticeUnknownOption {
	public static final definition = WordPress.plugin({
		notices: [AdminNotice.of(Sync.welcome, {tpye: Warning})]
	});
}
