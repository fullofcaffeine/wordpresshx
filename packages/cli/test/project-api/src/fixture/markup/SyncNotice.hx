package fixture.markup;

import fixture.notices.SyncSettings;
import wordpress.hx.hxx.Markup;
import wordpress.hx.hxx.ServerMarkup;

/** Server HXX notice messages: inline markup, or `Markup.empty()` for no notice. */
final class SyncNotice {
	public static function connected(settings:SyncSettings):ServerMarkup {
		if (settings.account == "") {
			return Markup.empty();
		} else {
			return <span>Connected as <strong>{settings.account}</strong>. <a href="/wp-admin/options-general.php?page=hook-tracer">Settings</a></span>;
		}
	}

	public static function plain(settings:SyncSettings):String {
		return settings.account;
	}
}
