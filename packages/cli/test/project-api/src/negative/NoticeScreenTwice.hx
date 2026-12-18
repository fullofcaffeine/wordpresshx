package negative;

import fixture.notices.Sync;
import fixture.notices.SyncSettings;
import wordpresshx.WordPress;

/** Each screen once. */
final class NoticeScreenTwice {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(SyncSettings)],
		notices: [AdminNotice.of(Sync.welcome, {screens: [SyncSettings, Plugins, SyncSettings]})]
	});
}
