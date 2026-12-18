package negative;

import fixture.notices.SyncSettings;
import wordpresshx.WordPress;

/** A markup function that returns a String would print raw HTML: in the markup package a message is `ServerMarkup`. */
final class NoticeMarkupString {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(SyncSettings)],
		notices: [AdminNotice.of(fixture.markup.SyncNotice.plain)]
	});
}
