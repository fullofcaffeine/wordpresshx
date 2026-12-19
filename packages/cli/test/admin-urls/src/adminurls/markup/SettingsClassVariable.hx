package adminurls.markup;

import adminurls.LinkSettings;
import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.WordPress;

/** A variable could hold any class, so the page is not known when the plugin is built. */
final class SettingsClassVariable {
	public static function link(label:String):ServerMarkup {
		final page = LinkSettings;
		return <a href={SettingsPage.url(page)}>{label}</a>;
	}
}
