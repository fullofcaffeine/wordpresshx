package negative;

import wordpresshx.WordPress;

final class KeepDataWithoutSettings {
	public static final definition = WordPress.plugin({keepDataOnUninstall: true});
}
