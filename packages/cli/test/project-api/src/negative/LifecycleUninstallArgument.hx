package negative;

import wordpresshx.WordPress;

final class LifecycleUninstallArgument {
	public static final definition = WordPress.plugin({onUninstall: cleanup});

	public static function cleanup(networkWide:Bool):Void {}
}
