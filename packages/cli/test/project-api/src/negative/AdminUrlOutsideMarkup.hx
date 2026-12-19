package negative;

import fixture.notices.SyncSettings;
import wordpress.hx.output.ValidatedUrl;
import wordpresshx.WordPress;

/** A typed admin link is for markup to write, so only the markup package may ask for one. */
final class AdminUrlOutsideMarkup {
	public static function settingsLink():ValidatedUrl {
		return SettingsPage.url(SyncSettings);
	}
}
