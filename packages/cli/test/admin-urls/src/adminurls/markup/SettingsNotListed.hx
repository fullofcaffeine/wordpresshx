package adminurls.markup;

import adminurls.SpareSettings;
import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.WordPress;

/** `settings` does not list SpareSettings, so no settings page has its URL. */
final class SettingsNotListed {
	public static function link(label:String):ServerMarkup {
		return <a href={SettingsPage.url(SpareSettings)}>{label}</a>;
	}
}
