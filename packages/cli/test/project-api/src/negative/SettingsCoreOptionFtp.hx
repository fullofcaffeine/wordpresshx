package negative;

import negative.settings.CredentialsSettings;
import wordpresshx.WordPress;

/** Plugin `ftp`: the field credentials would store WordPress's own ftp_credentials. */
final class SettingsCoreOptionFtp {
	public static final definition = WordPress.plugin({
		settings: [SettingsPage.of(CredentialsSettings)]
	});
}
