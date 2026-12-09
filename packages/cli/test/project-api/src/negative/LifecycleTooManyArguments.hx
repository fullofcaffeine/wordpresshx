package negative;

import wordpresshx.WordPress;

final class LifecycleTooManyArguments {
	public static final definition = WordPress.plugin({onDeactivate: deactivate});

	public static function deactivate(networkDeactivating:Bool, again:Bool):Void {}
}
