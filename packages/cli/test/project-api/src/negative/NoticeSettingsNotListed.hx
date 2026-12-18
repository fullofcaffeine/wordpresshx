package negative;

import fixture.notices.SyncSettings;
import wordpresshx.WordPress;

/** A settings class that `settings` does not list has no stored values to read. */
final class NoticeSettingsNotListed {
	public static final definition = WordPress.plugin({
		notices: [AdminNotice.of(fixture.notices.Sync.missingKey)]
	});
}
