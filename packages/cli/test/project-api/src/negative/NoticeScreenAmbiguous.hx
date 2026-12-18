package negative;

import fixture.notices.Sync;
import negative.notices.Dashboard;
import wordpresshx.WordPress;

/** `Dashboard` alone would name WordPress's Dashboard, not the settings page of the class `Dashboard`. */
final class NoticeScreenAmbiguous {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(Dashboard)],
		notices: [AdminNotice.of(Sync.welcome, {screens: [Dashboard]})]
	});
}
