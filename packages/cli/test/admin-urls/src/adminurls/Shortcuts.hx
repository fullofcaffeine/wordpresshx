package adminurls;

import wordpress.hx.output.ValidatedUrl;
import wordpresshx.WordPress;

/** Project code outside the markup package that markup calls: only markup may ask for a typed admin link. */
final class Shortcuts {
	public static function settings():ValidatedUrl {
		return SettingsPage.url(LinkSettings);
	}
}
