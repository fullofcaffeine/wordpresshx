package negative;

import fixture.notices.SyncSettings;
import wordpresshx.WordPress;

/**
	Compiled with a wordpress-hx-notice-messages entry that names
	`SyncNotice.plain`, which returns a `String`, as a rewritten plan would
	hand it to the reflaxe.php compile of the markup package
	(WordPress.checkMarkupCallbacks): the notice would print that string as
	HTML.
**/
final class MarkupNoticePlanned {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(SyncSettings)],
		notices: [AdminNotice.of(fixture.markup.SyncNotice.connected)]
	});
}
